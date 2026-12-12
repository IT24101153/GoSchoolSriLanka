using System.ComponentModel.DataAnnotations;
using GoSchool.Api.Data;
using GoSchool.Api.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GoSchool.Api.Controllers;

[ApiController]
[Route("api/admin")]
[Authorize(Roles = "Admin")]
public class AdminController(GoSchoolDbContext db) : ControllerBase
{
    [HttpGet("dashboard")]
    public async Task<IActionResult> Dashboard()
    {
        return Ok(new
        {
            activeDrivers = await db.Users.CountAsync(u => u.Role == UserRole.Driver && u.Status == AccountStatus.Active),
            pendingDrivers = await db.Users.CountAsync(u => u.Role == UserRole.Driver && u.Status == AccountStatus.Pending),
            registeredParents = await db.Users.CountAsync(u => u.Role == UserRole.Parent),
            registeredStudents = await db.Students.CountAsync(),
            totalVehicles = await db.Vehicles.CountAsync(),
            subscriptions = await SubscriptionSummary(),
        });
    }

    private async Task<object> SubscriptionSummary()
    {
        var today = Billing.Today();
        var states = (await Members().ToListAsync()).Select(d => Billing.State(d, today).Status).ToList();
        var (year, month) = BillingPeriod.Current();
        var (start, end) = Billing.MonthUtc(year, month);
        return new
        {
            active = states.Count(s => s == "Active"),
            notActive = states.Count(s => s == "NotActive"),
            suspended = states.Count(s => s == "Suspended"),
            waiting = await db.DriverSubscriptions.CountAsync(s => s.Status == PaymentStatus.Pending),
            revenue = await db.DriverSubscriptions
                .Where(s => s.Status == PaymentStatus.Completed && s.PaidAt >= start && s.PaidAt < end).SumAsync(s => s.Amount),
        };
    }

    /// Drivers the admin approved: the ones who owe a subscription, suspended or not.
    private IQueryable<User> Members() =>
        db.Users.Where(u => u.Role == UserRole.Driver && (u.Status == AccountStatus.Active || u.Status == AccountStatus.Suspended));

    [HttpGet("drivers")]
    public async Task<IActionResult> Drivers([FromQuery] AccountStatus? status)
    {
        var query = db.Users.Where(u => u.Role == UserRole.Driver);
        if (status is not null) query = query.Where(u => u.Status == status);
        var drivers = await query.Include(u => u.Vehicle).OrderByDescending(u => u.CreatedAt).ToListAsync();
        return Ok(drivers.Select(u => new
        {
            u.Id, u.FullName, u.Email, u.PhoneNumber, whatsApp = Dto.WhatsApp(u), u.Status, u.CreatedAt,
            vehicle = u.Vehicle is null ? null : Dto.Vehicle(u.Vehicle),
        }));
    }

    [HttpGet("drivers/{id:int}")]
    public async Task<IActionResult> Driver(int id)
    {
        var u = await db.Users
            .Include(x => x.Vehicle)
            .Include(x => x.Routes).ThenInclude(r => r.Stops)
            .FirstOrDefaultAsync(x => x.Id == id && x.Role == UserRole.Driver);
        if (u is null) return NotFound();

        return Ok(new
        {
            u.Id, u.FullName, u.Email, u.PhoneNumber, whatsApp = Dto.WhatsApp(u), u.Status, u.CreatedAt,
            bank = new { u.BankName, u.BankBranch, u.BankAccountNumber },
            vehicle = u.Vehicle is null ? null : Dto.Vehicle(u.Vehicle),
            routes = u.Routes.Select(Dto.Route),
            subscriptions = new
            {
                state = Dto.State(Billing.State(u, Billing.Today())),
                payments = (await db.DriverSubscriptions.Where(s => s.DriverId == id).OrderByDescending(s => s.SubmittedAt).ToListAsync())
                    .Select(Dto.SubscriptionPayment),
            },
            acceptedSeats = await db.Applications.CountAsync(a => a.Route.DriverId == id && a.Status == ApplicationStatus.Accepted),
            reviews = await db.Reviews.Where(r => r.DriverId == id).OrderByDescending(r => r.CreatedAt)
                .Select(r => new { r.Id, r.Rating, r.Comment, r.CreatedAt, parent = r.Parent.FullName }).ToListAsync(),
        });
    }

    [HttpPost("drivers/{id:int}/approve")]
    public Task<IActionResult> Approve(int id) => Review(id, AccountStatus.Active, "Your GoSchool driver account has been approved. You can now set up your routes.");

    [HttpPost("drivers/{id:int}/reject")]
    public Task<IActionResult> Reject(int id) => Review(id, AccountStatus.Rejected, "Your GoSchool driver registration was rejected.");

    private async Task<IActionResult> Review(int id, AccountStatus decision, string message)
    {
        var u = await db.Users.Include(x => x.Vehicle).FirstOrDefaultAsync(x => x.Id == id && x.Role == UserRole.Driver);
        if (u is null) return NotFound();
        if (u.Status != AccountStatus.Pending) return Conflict(new { message = $"Driver is already {u.Status}" });

        u.Status = decision;
        if (u.Vehicle is not null) u.Vehicle.ApprovalStatus = decision;
        db.Notify(u.Id, message);
        await db.SaveChangesAsync();
        return Ok(Dto.User(u));
    }

    [HttpGet("users")]
    public async Task<IActionResult> Users([FromQuery] UserRole? role)
    {
        var query = db.Users.Where(u => u.Role != UserRole.Admin);
        if (role is not null) query = query.Where(u => u.Role == role);
        var users = await query.OrderBy(u => u.FullName).ToListAsync();
        return Ok(users.Select(Dto.User));
    }

    [HttpPost("users/{id:int}/suspend")]
    public Task<IActionResult> Suspend(int id) => SetStatus(id, AccountStatus.Suspended);

    [HttpPost("users/{id:int}/reactivate")]
    public Task<IActionResult> Reactivate(int id) => SetStatus(id, AccountStatus.Active);

    private async Task<IActionResult> SetStatus(int id, AccountStatus status)
    {
        var u = await db.Users.FirstOrDefaultAsync(x => x.Id == id && x.Role != UserRole.Admin);
        if (u is null) return NotFound();
        if (u.Status is AccountStatus.Pending or AccountStatus.Rejected)
            return Conflict(new { message = $"Use the approval workflow for a {u.Status} driver" });

        u.Status = status;
        if (status == AccountStatus.Suspended) db.Sessions.RemoveRange(db.Sessions.Where(s => s.UserId == u.Id));
        await db.SaveChangesAsync();
        return Ok(Dto.User(u));
    }

    [HttpGet("vehicles")]
    public async Task<IActionResult> Vehicles()
    {
        var vehicles = await db.Vehicles.Include(v => v.Driver).OrderBy(v => v.RegistrationNumber).ToListAsync();
        return Ok(vehicles.Select(v => new
        {
            v.Id, v.RegistrationNumber, v.Capacity, v.PhotoUrls, v.ApprovalStatus,
            driver = Dto.User(v.Driver),
        }));
    }

    [HttpGet("students")]
    public async Task<IActionResult> Students()
    {
        var students = await db.Students
            .Include(s => s.Parent)
            .Include(s => s.Applications.Where(a => a.Status == ApplicationStatus.Accepted))
                .ThenInclude(a => a.Route).ThenInclude(r => r.Driver)
            .Include(s => s.Applications.Where(a => a.Status == ApplicationStatus.Accepted))
                .ThenInclude(a => a.Stop)
            .OrderBy(s => s.Name)
            .ToListAsync();
        return Ok(students.Select(s => new
        {
            s.Id, s.Name, s.School, s.SchoolAddress, s.PrimaryContactNumber, s.EmergencyContactNumber,
            parent = Dto.User(s.Parent),
            assignment = s.Applications.Select(a => new
            {
                routeId = a.RouteId,
                route = a.Route.Name,
                driver = a.Route.Driver.FullName,
                stop = a.Stop.School,
                arrivalTime = a.Stop.ArrivalTime,
            }).FirstOrDefault(),
        }));
    }

    [HttpGet("routes")]
    public async Task<IActionResult> Routes()
    {
        var routes = await db.Routes.Include(r => r.Driver).Include(r => r.Stops).OrderBy(r => r.Driver.FullName).ToListAsync();
        return Ok(routes.Select(r => new { driver = Dto.User(r.Driver), route = Dto.Route(r) }));
    }

    [HttpGet("payments")]
    public async Task<IActionResult> Payments([FromQuery] int? year, [FromQuery] int? month)
    {
        var query = db.Payments.AsQueryable();
        if (year is not null) query = query.Where(p => p.BillingYear == year);
        if (month is not null) query = query.Where(p => p.BillingMonth == month);
        var payments = await query
            .Include(p => p.Application).ThenInclude(a => a.Student).ThenInclude(s => s.Parent)
            .Include(p => p.Application).ThenInclude(a => a.Route).ThenInclude(r => r.Driver)
            .OrderByDescending(p => p.BillingYear).ThenByDescending(p => p.BillingMonth)
            .ToListAsync();
        return Ok(payments.Select(p => new
        {
            payment = Dto.Payment(p),
            student = p.Application.Student.Name,
            parent = p.Application.Student.Parent.FullName,
            driver = p.Application.Route.Driver.FullName,
            route = p.Application.Route.Name,
        }));
    }

    // --- GoSchool settings and driver subscriptions ---

    [HttpGet("settings")]
    public async Task<IActionResult> Settings() => Ok(await db.Settings.FirstAsync());

    [HttpPut("settings")]
    public async Task<IActionResult> UpdateSettings(SettingsRequest req)
    {
        var settings = await db.Settings.FirstAsync();
        settings.SubscriptionPrice = req.SubscriptionPrice;
        settings.WhatsAppNumber = string.IsNullOrWhiteSpace(req.WhatsAppNumber) ? null : req.WhatsAppNumber.Trim();
        settings.BankDetails = string.IsNullOrWhiteSpace(req.BankDetails) ? null : req.BankDetails.Trim();
        await db.SaveChangesAsync();
        return Ok(settings);
    }

    [HttpGet("subscriptions")]
    public async Task<IActionResult> Subscriptions()
    {
        var today = Billing.Today();
        var drivers = await Members().OrderBy(u => u.FullName).ToListAsync();
        var waiting = await db.DriverSubscriptions.Where(s => s.Status == PaymentStatus.Pending).ToDictionaryAsync(s => s.DriverId);
        var payments = await db.DriverSubscriptions.Include(s => s.Driver)
            .Where(s => s.Status == PaymentStatus.Completed).OrderByDescending(s => s.PaidAt).ToListAsync();
        return Ok(new
        {
            price = (await db.Settings.FirstAsync()).SubscriptionPrice,
            drivers = drivers.Select(d => new
            {
                driver = Dto.User(d),
                state = Dto.State(Billing.State(d, today)),
                waiting = waiting.TryGetValue(d.Id, out var w) ? Dto.SubscriptionPayment(w) : null,
            }),
            payments = payments.Select(p => new { payment = Dto.SubscriptionPayment(p), driver = Dto.User(p.Driver) }),
        });
    }

    [HttpPost("subscriptions/{id:int}/approve")]
    public async Task<IActionResult> ApproveSubscription(int id)
    {
        var s = await db.DriverSubscriptions.Include(x => x.Driver).FirstOrDefaultAsync(x => x.Id == id);
        if (s is null) return NotFound();
        if (s.Status == PaymentStatus.Completed) return Conflict(new { message = "Already approved" });
        Approve(s);
        await db.SaveChangesAsync();
        return Ok(Dto.SubscriptionPayment(s));
    }

    [HttpPost("subscriptions/{id:int}/reject")]
    public async Task<IActionResult> RejectSubscription(int id)
    {
        var s = await db.DriverSubscriptions.FirstOrDefaultAsync(x => x.Id == id && x.Status == PaymentStatus.Pending);
        if (s is null) return NotFound();
        db.DriverSubscriptions.Remove(s);
        db.Notify(s.DriverId, "Your GoSchool payment receipt was not accepted. Please contact GoSchool.");
        await db.SaveChangesAsync();
        return NoContent();
    }

    [HttpPost("drivers/{id:int}/subscription/cash")]
    public async Task<IActionResult> RecordSubscriptionCash(int id)
    {
        var driver = await Members().FirstOrDefaultAsync(u => u.Id == id);
        if (driver is null) return NotFound();
        var s = new DriverSubscription { Driver = driver, Amount = (await db.Settings.FirstAsync()).SubscriptionPrice, Method = PaymentMethod.Cash };
        db.DriverSubscriptions.Add(s);
        Approve(s);
        await db.SaveChangesAsync();
        return Ok(Dto.SubscriptionPayment(s));
    }

    [HttpPost("drivers/{id:int}/remind")]
    public async Task<IActionResult> RemindDriver(int id)
    {
        if (!await Members().AnyAsync(u => u.Id == id)) return NotFound();
        var price = (await db.Settings.FirstAsync()).SubscriptionPrice;
        db.Notify(id, $"Please pay your GoSchool subscription of LKR {price:0.##}.");
        await db.SaveChangesAsync();
        return NoContent();
    }

    /// 30 more days for the driver; a suspended driver is let back in, starting from today.
    private void Approve(DriverSubscription s)
    {
        var driver = s.Driver;
        var restart = driver.Status == AccountStatus.Suspended || driver.PaidUntil is null;
        var (from, to) = Billing.NextCover(driver.PaidUntil, restart, Billing.Today());
        s.Status = PaymentStatus.Completed;
        s.PaidAt = DateTime.UtcNow;
        s.CoversFrom = from;
        s.CoversTo = to;
        s.InvoiceKey = Billing.InvoiceKey();
        driver.PaidUntil = to;
        if (driver.Status == AccountStatus.Suspended) driver.Status = AccountStatus.Active;
        db.Notify(driver.Id, $"Your GoSchool payment was approved. You are paid until {to:d MMM yyyy}.");
    }
}

public record SettingsRequest([Range(0, 1_000_000)] decimal SubscriptionPrice, string? WhatsAppNumber, string? BankDetails);
