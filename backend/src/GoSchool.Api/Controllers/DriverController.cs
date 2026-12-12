using System.ComponentModel.DataAnnotations;
using GoSchool.Api.Data;
using GoSchool.Api.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GoSchool.Api.Controllers;

[ApiController]
[Route("api/driver")]
[Authorize(Policy = "ActiveDriver")]
public class DriverController(GoSchoolDbContext db) : ControllerBase
{
    private int DriverId => User.UserId();

    [HttpGet("me")]
    public async Task<IActionResult> Me()
    {
        var u = await db.Users.Include(x => x.Vehicle).FirstAsync(x => x.Id == DriverId);
        return Ok(new
        {
            user = Dto.User(u),
            vehicle = u.Vehicle is null ? null : Dto.Vehicle(u.Vehicle),
            bank = new { u.BankName, u.BankBranch, u.BankAccountNumber },
            acceptedSeats = await db.Applications.CountAsync(a => a.Route.DriverId == DriverId && a.Status == ApplicationStatus.Accepted),
            pendingRequests = await db.Applications.CountAsync(a => a.Route.DriverId == DriverId && a.Status == ApplicationStatus.Pending),
            subscription = Dto.State(Billing.State(u, Billing.Today())),
            rating = Dto.Rating(await db.Reviews.Where(r => r.DriverId == DriverId).Select(r => r.Rating).ToListAsync()),
            tripRouteId = u.Vehicle?.TripRouteId,
        });
    }

    [HttpPut("bank")]
    public async Task<IActionResult> UpdateBank(BankDetailsRequest req)
    {
        var u = await db.Users.FirstAsync(x => x.Id == DriverId);
        u.BankName = req.BankName;
        u.BankBranch = req.BankBranch;
        u.BankAccountNumber = req.BankAccountNumber;
        await db.SaveChangesAsync();
        return Ok(new { u.BankName, u.BankBranch, u.BankAccountNumber });
    }

    [HttpPut("vehicle")]
    public async Task<IActionResult> UpdateVehicle(VehicleRequest req)
    {
        var vehicle = await db.Vehicles.FirstAsync(v => v.DriverId == DriverId);
        var accepted = await db.Applications.CountAsync(a => a.Route.DriverId == DriverId && a.Status == ApplicationStatus.Accepted);
        if (req.Capacity < accepted) return Conflict(new { message = $"{accepted} seats are already taken; capacity cannot go below that" });
        vehicle.RegistrationNumber = req.RegistrationNumber.Trim();
        vehicle.Capacity = req.Capacity;
        await db.SaveChangesAsync();
        return Ok(Dto.Vehicle(vehicle));
    }

    // --- Live trip ---
    // shortcut: the van's position is whatever the driver's phone last posted while the app is open; add background location and a history table when route replay matters

    [HttpGet("trip")]
    public async Task<IActionResult> Trip()
    {
        var routeId = await db.Vehicles.Where(v => v.DriverId == DriverId).Select(v => v.TripRouteId).FirstAsync();
        if (routeId is null) return Ok(new { routeId, students = Array.Empty<object>() });

        var today = BillingPeriod.TodayStartUtc();
        var students = await db.Applications
            .Where(a => a.RouteId == routeId && a.Status == ApplicationStatus.Accepted)
            .OrderBy(a => a.Stop.Sequence).ThenBy(a => a.Student.Name)
            .Select(a => new
            {
                applicationId = a.Id,
                student = a.Student.Name,
                parentPhone = a.Student.Parent.PhoneNumber,
                parentWhatsApp = Billing.WhatsApp(a.Student.Parent.WhatsAppNumber ?? a.Student.Parent.PhoneNumber),
                stop = new { a.Stop.Sequence, a.Stop.School, a.Stop.PickupAddress },
                lastEvent = db.TripEvents.Where(e => e.ApplicationId == a.Id && e.At >= today)
                    .OrderByDescending(e => e.At).Select(e => (TripEventType?)e.Type).FirstOrDefault(),
            })
            .ToListAsync();
        return Ok(new { routeId, students });
    }

    [HttpPost("trip/start")]
    public async Task<IActionResult> StartTrip(StartTripRequest req)
    {
        var route = await OwnedRoute(req.RouteId);
        if (route is null) return NotFound();
        var vehicle = await db.Vehicles.FirstAsync(v => v.DriverId == DriverId);
        vehicle.TripRouteId = route.Id;
        vehicle.Latitude = vehicle.Longitude = null;
        vehicle.LocationAt = null;
        var riders = await db.Applications.Where(a => a.RouteId == route.Id && a.Status == ApplicationStatus.Accepted)
            .Select(a => new { a.Student.ParentId, a.Student.Name }).ToListAsync();
        foreach (var r in riders) db.Notify(r.ParentId, $"The van for {r.Name} has started route {route.Name}. You can track it live.");
        await db.SaveChangesAsync();
        return Ok(new { routeId = route.Id });
    }

    [HttpPost("trip/location")]
    public async Task<IActionResult> ReportLocation(LocationRequest req)
    {
        var vehicle = await db.Vehicles.FirstAsync(v => v.DriverId == DriverId);
        if (vehicle.TripRouteId is null) return Conflict(new { message = "No trip in progress" });
        vehicle.Latitude = req.Latitude;
        vehicle.Longitude = req.Longitude;
        vehicle.LocationAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        return NoContent();
    }

    [HttpPost("trip/stop")]
    public async Task<IActionResult> StopTrip()
    {
        var vehicle = await db.Vehicles.FirstAsync(v => v.DriverId == DriverId);
        vehicle.TripRouteId = null;
        await db.SaveChangesAsync();
        return NoContent();
    }

    [HttpPost("trip/mark")]
    public async Task<IActionResult> Mark(MarkRequest req)
    {
        var a = await db.Applications.Include(x => x.Student)
            .FirstOrDefaultAsync(x => x.Id == req.ApplicationId && x.Route.DriverId == DriverId && x.Status == ApplicationStatus.Accepted);
        if (a is null) return NotFound();
        var e = new TripEvent { ApplicationId = a.Id, Type = req.Type };
        db.TripEvents.Add(e);
        var what = req.Type == TripEventType.PickedUp ? "was picked up" : "was dropped off";
        db.Notify(a.Student.ParentId, $"{a.Student.Name} {what} at {BillingPeriod.LocalTime(e.At)}.");
        await db.SaveChangesAsync();
        return Ok(new { e.Id, e.Type, e.At });
    }

    // --- Routes & stops ---

    [HttpGet("routes")]
    public async Task<IActionResult> Routes()
    {
        var routes = await db.Routes.Where(r => r.DriverId == DriverId).Include(r => r.Stops).OrderBy(r => r.Name).ToListAsync();
        return Ok(routes.Select(Dto.Route));
    }

    [HttpPost("routes")]
    public async Task<IActionResult> CreateRoute(RouteRequest req)
    {
        var route = new DriverRoute { DriverId = DriverId, Name = req.Name, PricePerDay = req.PricePerDay, PricePerMonth = req.PricePerMonth, PricingType = req.PricingType };
        db.Routes.Add(route);
        await db.SaveChangesAsync();
        return Ok(Dto.Route(route));
    }

    [HttpPut("routes/{id:int}")]
    public async Task<IActionResult> UpdateRoute(int id, RouteRequest req)
    {
        var route = await OwnedRoute(id);
        if (route is null) return NotFound();
        route.Name = req.Name;
        route.PricePerDay = req.PricePerDay;
        route.PricePerMonth = req.PricePerMonth;
        route.PricingType = req.PricingType;
        await db.SaveChangesAsync();
        return Ok(Dto.Route(route));
    }

    [HttpDelete("routes/{id:int}")]
    public async Task<IActionResult> DeleteRoute(int id)
    {
        var route = await OwnedRoute(id);
        if (route is null) return NotFound();
        if (await db.Applications.AnyAsync(a => a.RouteId == id)) return Conflict(new { message = "Route has seat applications; it cannot be deleted" });
        db.Routes.Remove(route);
        await db.SaveChangesAsync();
        return NoContent();
    }

    [HttpPost("routes/{id:int}/stops")]
    public async Task<IActionResult> AddStop(int id, StopRequest req)
    {
        var route = await OwnedRoute(id);
        if (route is null) return NotFound();
        var stop = new RouteStop { RouteId = id };
        Apply(stop, req);
        db.RouteStops.Add(stop);
        await db.SaveChangesAsync();
        return Ok(Dto.Stop(stop));
    }

    [HttpPut("stops/{id:int}")]
    public async Task<IActionResult> UpdateStop(int id, StopRequest req)
    {
        var stop = await OwnedStop(id);
        if (stop is null) return NotFound();
        Apply(stop, req);
        await db.SaveChangesAsync();
        return Ok(Dto.Stop(stop));
    }

    [HttpDelete("stops/{id:int}")]
    public async Task<IActionResult> DeleteStop(int id)
    {
        var stop = await OwnedStop(id);
        if (stop is null) return NotFound();
        if (await db.Applications.AnyAsync(a => a.RouteStopId == id)) return Conflict(new { message = "Stop has seat applications; it cannot be deleted" });
        db.RouteStops.Remove(stop);
        await db.SaveChangesAsync();
        return NoContent();
    }

    private Task<DriverRoute?> OwnedRoute(int id) =>
        db.Routes.Include(r => r.Stops).FirstOrDefaultAsync(r => r.Id == id && r.DriverId == DriverId);

    private Task<RouteStop?> OwnedStop(int id) =>
        db.RouteStops.FirstOrDefaultAsync(s => s.Id == id && s.Route.DriverId == DriverId);

    private static void Apply(RouteStop stop, StopRequest req)
    {
        stop.Sequence = req.Sequence;
        stop.School = req.School;
        stop.PickupAddress = req.PickupAddress;
        stop.Latitude = req.Latitude;
        stop.Longitude = req.Longitude;
        stop.ArrivalTime = req.ArrivalTime;
    }

    // --- Seat applications ---

    [HttpGet("applications")]
    public async Task<IActionResult> Applications([FromQuery] ApplicationStatus? status)
    {
        var query = db.Applications.Where(a => a.Route.DriverId == DriverId);
        if (status is not null) query = query.Where(a => a.Status == status);
        var apps = await query
            .Include(a => a.Student).ThenInclude(s => s.Parent)
            .Include(a => a.Route)
            .Include(a => a.Stop)
            .OrderByDescending(a => a.AppliedAt)
            .ToListAsync();
        return Ok(apps.Select(a => new
        {
            a.Id, a.Status, a.AppliedAt, a.RespondedAt,
            student = new { a.Student.Id, a.Student.Name, a.Student.School, a.Student.SchoolAddress },
            parent = new { a.Student.Parent.Id, a.Student.Parent.FullName, a.Student.Parent.PhoneNumber, whatsApp = Dto.WhatsApp(a.Student.Parent), a.Student.Parent.HomeAddress },
            route = new { a.Route.Id, a.Route.Name },
            stop = Dto.Stop(a.Stop),
        }));
    }

    [HttpPost("applications/{id:int}/accept")]
    public async Task<IActionResult> Accept(int id)
    {
        var a = await PendingApplication(id);
        if (a is null) return NotFound();
        if (a.Status != ApplicationStatus.Pending) return Conflict(new { message = $"Application is already {a.Status}" });

        // shortcut: check-then-write; two accepts in the same instant can overbook by one seat, serialize in a transaction if that bites
        var capacity = await db.Vehicles.Where(v => v.DriverId == DriverId).Select(v => v.Capacity).FirstAsync();
        var accepted = await db.Applications.CountAsync(x => x.Route.DriverId == DriverId && x.Status == ApplicationStatus.Accepted);
        if (accepted >= capacity) return Conflict(new { message = "Vehicle is full" });

        a.Status = ApplicationStatus.Accepted;
        a.RespondedAt = DateTime.UtcNow;
        a.PaymentDay = Billing.PaymentDay(a.RespondedAt.Value);
        db.Notify(a.Student.ParentId, $"Seat request for {a.Student.Name} on route {a.Route.Name} was accepted.");
        await db.SaveChangesAsync();
        return Ok(new { a.Id, a.Status, a.RespondedAt });
    }

    [HttpPut("applications/{id:int}/payment-day")]
    public async Task<IActionResult> SetPaymentDay(int id, PaymentDayRequest req)
    {
        var a = await db.Applications.FirstOrDefaultAsync(x => x.Id == id && x.Route.DriverId == DriverId && x.Status == ApplicationStatus.Accepted);
        if (a is null) return NotFound();
        a.PaymentDay = req.PaymentDay;
        await db.SaveChangesAsync();
        return Ok(new { a.Id, a.PaymentDay });
    }

    [HttpPost("applications/{id:int}/decline")]
    public async Task<IActionResult> Decline(int id)
    {
        var a = await PendingApplication(id);
        if (a is null) return NotFound();
        if (a.Status != ApplicationStatus.Pending) return Conflict(new { message = $"Application is already {a.Status}" });

        a.Status = ApplicationStatus.Declined;
        a.RespondedAt = DateTime.UtcNow;
        db.Notify(a.Student.ParentId, $"Seat request for {a.Student.Name} on route {a.Route.Name} was declined.");
        await db.SaveChangesAsync();
        return Ok(new { a.Id, a.Status, a.RespondedAt });
    }

    private Task<Application?> PendingApplication(int id) =>
        db.Applications.Include(a => a.Student).Include(a => a.Route)
            .FirstOrDefaultAsync(a => a.Id == id && a.Route.DriverId == DriverId);

    // --- Payments ---

    [HttpGet("payments")]
    public async Task<IActionResult> Payments([FromQuery] int? year, [FromQuery] int? month)
    {
        var (y, m) = Period(year, month);
        var (start, end) = Billing.MonthUtc(y, m);
        var seats = await db.Applications
            .Where(a => a.Route.DriverId == DriverId && a.Status == ApplicationStatus.Accepted && a.RespondedAt < end)
            .Include(a => a.Student).ThenInclude(s => s.Parent)
            .Include(a => a.Route)
            .Include(a => a.Payments.Where(p => p.BillingYear == y && p.BillingMonth == m))
            .OrderBy(a => a.Student.Name)
            .ToListAsync();
        var pickups = await db.PickupsAsync(seats.Select(a => a.Id).ToList(), start, end);
        var today = Billing.Today();
        var items = seats.Select(a =>
        {
            var fee = Dto.Fee(a, y, m, pickups[a.Id], today);
            return new
            {
                applicationId = a.Id,
                student = a.Student.Name,
                parent = new { a.Student.Parent.Id, a.Student.Parent.FullName, a.Student.Parent.PhoneNumber, whatsApp = Dto.WhatsApp(a.Student.Parent) },
                route = a.Route.Name,
                a.Route.PricingType,
                a.Route.PricePerDay,
                a.PaymentDay,
                amountDue = fee.Amount,
                fee,
                payment = fee.Payment,
            };
        });
        return Ok(new { year = y, month = m, items });
    }

    [HttpPost("payments")]
    public async Task<IActionResult> LogCashPayment(ManualPaymentRequest req)
    {
        var a = await db.Applications.Include(x => x.Route).Include(x => x.Student)
            .Include(x => x.Payments.Where(p => p.BillingYear == req.BillingYear && p.BillingMonth == req.BillingMonth))
            .FirstOrDefaultAsync(x => x.Id == req.ApplicationId && x.Route.DriverId == DriverId && x.Status == ApplicationStatus.Accepted);
        if (a is null) return NotFound();
        if (!Billing.Payable(a.Route, req.BillingYear, req.BillingMonth))
            return Conflict(new { message = "Days are still being counted until the month ends" });

        var (start, end) = Billing.MonthUtc(req.BillingYear, req.BillingMonth);
        var fee = Dto.Fee(a, req.BillingYear, req.BillingMonth, (await db.PickupsAsync([a.Id], start, end))[a.Id], Billing.Today());
        var p = a.Payments.FirstOrDefault();
        if (p is null)
        {
            p = new Payment { ApplicationId = a.Id, BillingYear = req.BillingYear, BillingMonth = req.BillingMonth };
            db.Payments.Add(p);
        }
        p.Amount = req.Amount ?? fee.Amount;
        p.Method = PaymentMethod.Cash;
        p.Status = PaymentStatus.Completed;
        p.PaidAt = DateTime.UtcNow;
        p.InvoiceKey ??= Billing.InvoiceKey();
        db.Notify(a.Student.ParentId, $"Cash payment of LKR {p.Amount} for {a.Student.Name} ({req.BillingYear}-{req.BillingMonth:00}) was recorded.");
        await db.SaveChangesAsync();
        return Ok(Dto.Payment(p));
    }

    [HttpPost("payments/{id:int}/confirm")]
    public async Task<IActionResult> ConfirmPayment(int id)
    {
        var p = await db.Payments.Include(x => x.Application).ThenInclude(a => a.Student)
            .FirstOrDefaultAsync(x => x.Id == id && x.Application.Route.DriverId == DriverId);
        if (p is null) return NotFound();
        if (p.Status == PaymentStatus.Completed) return Conflict(new { message = "Already confirmed" });

        p.Status = PaymentStatus.Completed;
        p.PaidAt = DateTime.UtcNow;
        p.InvoiceKey ??= Billing.InvoiceKey();
        db.Notify(p.Application.Student.ParentId, $"Your {p.BillingYear}-{p.BillingMonth:00} payment for {p.Application.Student.Name} was confirmed.");
        await db.SaveChangesAsync();
        return Ok(Dto.Payment(p));
    }

    /// Reminds each parent whose oldest unpaid fee is late or due today; one message per child.
    [HttpPost("reminders")]
    public async Task<IActionResult> SendReminders()
    {
        var seats = await db.Applications
            .Where(a => a.Route.DriverId == DriverId && a.Status == ApplicationStatus.Accepted && a.RespondedAt != null)
            .Include(a => a.Student).Include(a => a.Route).Include(a => a.Payments)
            .ToListAsync();
        if (seats.Count == 0) return Ok(new { sent = 0 });
        var pickups = await db.PickupsAsync(seats.Select(a => a.Id).ToList(), seats.Min(a => a.RespondedAt!.Value).AddMonths(-1), DateTime.UtcNow);
        var today = Billing.Today();
        var sent = 0;
        foreach (var a in seats)
        {
            var late = Dto.Fees(a, pickups[a.Id], today).FirstOrDefault(f => f.Status == "Overdue" || (f.Status == "Due" && f.DueOn == today));
            if (late is null) continue;
            db.Notify(a.Student.ParentId, $"Reminder: LKR {late.Amount:0.##} for {a.Student.Name} on route {a.Route.Name} was due on {late.DueOn:d MMM yyyy}.");
            sent++;
        }
        await db.SaveChangesAsync();
        return Ok(new { sent });
    }

    // --- GoSchool subscription: reachable while suspended, since paying is how a suspended driver gets back in ---

    [AllowSuspended]
    [HttpGet("subscription")]
    public async Task<IActionResult> Subscription()
    {
        var u = await db.Users.FirstAsync(x => x.Id == DriverId);
        var settings = await db.Settings.FirstAsync();
        var payments = await db.DriverSubscriptions.Where(s => s.DriverId == DriverId).OrderByDescending(s => s.SubmittedAt).ToListAsync();
        var waiting = payments.FirstOrDefault(p => p.Status == PaymentStatus.Pending);
        return Ok(new
        {
            state = Dto.State(Billing.State(u, Billing.Today())),
            price = settings.SubscriptionPrice,
            settings.BankDetails,
            whatsApp = Billing.WhatsApp(settings.WhatsAppNumber),
            waiting = waiting is null ? null : Dto.SubscriptionPayment(waiting),
            payments = payments.Where(p => p.Status == PaymentStatus.Completed).Select(Dto.SubscriptionPayment),
        });
    }

    [AllowSuspended]
    [HttpPost("subscription/payments")]
    public async Task<IActionResult> PaySubscription(SubscriptionPaymentRequest req)
    {
        if (string.IsNullOrWhiteSpace(req.SlipImageUrl)) return BadRequest(new { message = "Upload the payment receipt first" });
        if (await db.DriverSubscriptions.AnyAsync(s => s.DriverId == DriverId && s.Status == PaymentStatus.Pending))
            return Conflict(new { message = "Your last payment is still waiting for approval" });

        var driver = await db.Users.FirstAsync(x => x.Id == DriverId);
        var payment = new DriverSubscription
        {
            DriverId = DriverId, Amount = (await db.Settings.FirstAsync()).SubscriptionPrice, SlipImageUrl = req.SlipImageUrl.Trim(),
        };
        db.DriverSubscriptions.Add(payment);
        foreach (var adminId in await db.Users.Where(x => x.Role == UserRole.Admin).Select(x => x.Id).ToListAsync())
            db.Notify(adminId, $"{driver.FullName} sent a GoSchool subscription receipt for approval.");
        await db.SaveChangesAsync();
        return Ok(Dto.SubscriptionPayment(payment));
    }

    private static (int, int) Period(int? year, int? month) =>
        year is not null && month is not null ? (year.Value, month.Value) : BillingPeriod.Current();
}

public record SubscriptionPaymentRequest(string SlipImageUrl);

public record PaymentDayRequest([Range(1, 28)] int PaymentDay);

public record VehicleRequest([MinLength(1)] string RegistrationNumber, [Range(1, 100)] int Capacity);

public record StartTripRequest(int RouteId);

public record LocationRequest([Range(-90, 90)] double Latitude, [Range(-180, 180)] double Longitude);

public record MarkRequest(int ApplicationId, TripEventType Type);

public record BankDetailsRequest(string BankName, string BankBranch, string BankAccountNumber);

public record RouteRequest(
    string Name,
    [Range(0, 1_000_000)] decimal PricePerDay,
    [Range(0, 1_000_000)] decimal PricePerMonth,
    PricingType PricingType = PricingType.Monthly);

public record StopRequest(
    int Sequence,
    string School,
    string PickupAddress,
    [Range(-90, 90)] double Latitude,
    [Range(-180, 180)] double Longitude,
    TimeOnly ArrivalTime);

public record ManualPaymentRequest(
    int ApplicationId,
    [Range(2024, 2100)] int BillingYear,
    [Range(1, 12)] int BillingMonth,
    [Range(0, 1_000_000)] decimal? Amount);

