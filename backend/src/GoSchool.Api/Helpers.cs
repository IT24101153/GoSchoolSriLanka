using System.Security.Claims;
using System.Security.Cryptography;
using GoSchool.Api.Data;
using GoSchool.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace GoSchool.Api;

public static class BillingPeriod
{
    private static readonly TimeZoneInfo Colombo = TimeZoneInfo.FindSystemTimeZoneById("Asia/Colombo");

    public static (int Year, int Month) Current()
    {
        var now = TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, Colombo);
        return (now.Year, now.Month);
    }

    /// Midnight today in Colombo, as UTC: the cut-off for "today's" pickups and drop-offs.
    public static DateTime TodayStartUtc()
    {
        var now = TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, Colombo);
        return TimeZoneInfo.ConvertTimeToUtc(now.Date, Colombo);
    }

    public static string LocalTime(DateTime utc) => TimeZoneInfo.ConvertTimeFromUtc(utc, Colombo).ToString("HH:mm");

    public static DateTime ToColombo(DateTime utc) => TimeZoneInfo.ConvertTimeFromUtc(utc, Colombo);

    public static DateTime ToUtc(DateTime colombo) => TimeZoneInfo.ConvertTimeToUtc(colombo, Colombo);
}

public record SubscriptionState(string Status, DateOnly? PaidUntil, int? DaysOverdue);

public record Fee(int Year, int Month, decimal Amount, int? Days, DateOnly DueOn, string Status, int? DaysOverdue, object? Payment);

/// The date and money rules for drivers' subscriptions and parents' fees. Checked by backend/checks.cs.
public static class Billing
{
    public const int SubscriptionDays = 30;

    public static DateOnly Today() => DateOnly.FromDateTime(BillingPeriod.ToColombo(DateTime.UtcNow));

    /// The 30 days an approved payment covers: from the day after the old cover, so time used while late is paid for,
    /// or from the approval day for a first payment or a driver who could not use the app while suspended.
    public static (DateOnly From, DateOnly To) NextCover(DateOnly? paidUntil, bool restart, DateOnly approvedOn)
    {
        var from = paidUntil is null || restart ? approvedOn : paidUntil.Value.AddDays(1);
        return (from, from.AddDays(SubscriptionDays - 1));
    }

    public static SubscriptionState State(User driver, DateOnly today)
    {
        var overdue = driver.PaidUntil is { } until && until < today ? today.DayNumber - until.DayNumber : (int?)null;
        var status = driver.Status == AccountStatus.Suspended ? "Suspended"
            : driver.PaidUntil is { } paid && paid >= today ? "Active"
            : "NotActive";
        return new SubscriptionState(status, driver.PaidUntil, overdue);
    }

    /// The day a seat's monthly fee falls due: the day it was accepted, in Colombo, so every month has it.
    public static int PaymentDay(DateTime acceptedUtc) => Math.Min(BillingPeriod.ToColombo(acceptedUtc).Day, 28);

    /// A month's fee is due on the payment day of the following month.
    public static DateOnly DueOn(int year, int month, int paymentDay) => new DateOnly(year, month, paymentDay).AddMonths(1);

    public static decimal Fee(DriverRoute route, int daysRidden) =>
        route.PricingType == PricingType.Daily ? route.PricePerDay * daysRidden : route.PricePerMonth;

    /// The calendar month in Colombo, as UTC bounds: [start, end).
    public static (DateTime StartUtc, DateTime EndUtc) MonthUtc(int year, int month)
    {
        var start = new DateTime(year, month, 1, 0, 0, 0, DateTimeKind.Unspecified);
        return (BillingPeriod.ToUtc(start), BillingPeriod.ToUtc(start.AddMonths(1)));
    }

    /// The months a seat pays for: from the month it was accepted, to this month, or to last month on a daily route
    /// whose current month is still being counted.
    public static List<(int Year, int Month)> MonthsOwed(DateTime acceptedUtc, PricingType type, (int Year, int Month) current)
    {
        var accepted = BillingPeriod.ToColombo(acceptedUtc);
        var last = new DateOnly(current.Year, current.Month, 1).AddMonths(type == PricingType.Daily ? -1 : 0);
        var months = new List<(int, int)>();
        for (var m = new DateOnly(accepted.Year, accepted.Month, 1); m <= last; m = m.AddMonths(1)) months.Add((m.Year, m.Month));
        return months;
    }

    /// A daily route's fee is only known once its month is over.
    public static bool Payable(DriverRoute route, int year, int month) =>
        route.PricingType != PricingType.Daily || (year, month).CompareTo(BillingPeriod.Current()) < 0;

    public static string FeeStatus(PaymentStatus? payment, bool counting, DateOnly dueOn, DateOnly today) => payment switch
    {
        PaymentStatus.Completed => "Paid",
        PaymentStatus.Pending => "Waiting",
        _ when counting => "Counting",
        _ => today > dueOn ? "Overdue" : "Due",
    };

    public static int DaysRidden(IEnumerable<DateTime> pickedUpUtc) =>
        pickedUpUtc.Select(t => BillingPeriod.ToColombo(t).Date).Distinct().Count();

    /// The number as WhatsApp links want it: digits with Sri Lanka's 94 in front of a local number.
    public static string WhatsApp(string? number)
    {
        var digits = new string((number ?? "").Where(char.IsAsciiDigit).ToArray());
        if (digits.StartsWith('0')) return "94" + digits[1..];
        if (digits.Length == 9 && digits.StartsWith('7')) return "94" + digits;
        return digits;
    }

    /// 128 random bits: an invoice link nobody can guess.
    public static string InvoiceKey() => Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant();
}

public static class Geo
{
    public static double DistanceKm(double lat1, double lon1, double lat2, double lon2)
    {
        const double earthRadiusKm = 6371.0;
        var dLat = ToRadians(lat2 - lat1);
        var dLon = ToRadians(lon2 - lon1);
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2)
                + Math.Cos(ToRadians(lat1)) * Math.Cos(ToRadians(lat2)) * Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
        return earthRadiusKm * 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));
    }

    private static double ToRadians(double degrees) => degrees * Math.PI / 180.0;
}

public static class Tokens
{
    public static string New() => Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
}

public static class Extensions
{
    public static int UserId(this ClaimsPrincipal principal) =>
        int.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)!);

    public static string? BearerToken(this HttpRequest request)
    {
        var header = request.Headers.Authorization.ToString();
        if (!header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase)) return null;
        var token = header["Bearer ".Length..].Trim();
        return token.Length == 0 ? null : token;
    }

    /// "Picked up" times for these seats in [fromUtc, toUtc), by seat.
    public static async Task<ILookup<int, DateTime>> PickupsAsync(this GoSchoolDbContext db, ICollection<int> applicationIds, DateTime fromUtc, DateTime toUtc) =>
        (await db.TripEvents
            .Where(e => applicationIds.Contains(e.ApplicationId) && e.Type == TripEventType.PickedUp && e.At >= fromUtc && e.At < toUtc)
            .Select(e => new { e.ApplicationId, e.At }).ToListAsync())
        .ToLookup(e => e.ApplicationId, e => e.At);

    public static void Notify(this GoSchoolDbContext db, int userId, string message) =>
        db.Notifications.Add(new Notification { UserId = userId, Message = message });
}

public static class Dto
{
    public static object User(User u) => new
    {
        u.Id, u.Role, u.FullName, u.Email, u.PhoneNumber, u.WhatsAppNumber, whatsApp = WhatsApp(u), u.Status, u.EmailVerified,
    };

    /// The digits a wa.me link needs: the person's WhatsApp number, or their phone number when they gave none.
    public static string WhatsApp(User u) => Billing.WhatsApp(string.IsNullOrWhiteSpace(u.WhatsAppNumber) ? u.PhoneNumber : u.WhatsAppNumber);

    public static string? InvoiceUrl(string? key) => key is null ? null : $"/invoices/{key}";

    public static object SubscriptionPayment(DriverSubscription s) => new
    {
        s.Id, s.DriverId, s.Amount, s.Method, s.Status, s.SlipImageUrl, s.SubmittedAt, s.PaidAt, s.CoversFrom, s.CoversTo,
        invoiceUrl = InvoiceUrl(s.InvoiceKey),
    };

    public static object State(SubscriptionState s) => new { s.Status, s.PaidUntil, s.DaysOverdue };

    public static object Vehicle(Vehicle v) => new { v.Id, v.RegistrationNumber, v.Capacity, v.PhotoUrls, v.ApprovalStatus };

    public static object Rating(IEnumerable<int> ratings)
    {
        var all = ratings.ToList();
        return new { average = all.Count == 0 ? (double?)null : Math.Round(all.Average(), 1), count = all.Count };
    }

    public static object Stop(RouteStop s) => new { s.Id, s.Sequence, s.School, s.PickupAddress, s.Latitude, s.Longitude, s.ArrivalTime };

    public static object Route(DriverRoute r) => new
    {
        r.Id, r.Name, r.PricePerDay, r.PricePerMonth, r.PricingType,
        stops = r.Stops.OrderBy(s => s.Sequence).Select(Stop),
    };

    public static object Payment(Payment p) => new
    {
        p.Id, p.ApplicationId, p.BillingYear, p.BillingMonth, p.Amount, p.Method, p.Status, p.SlipImageUrl, p.PaidAt,
        invoiceUrl = InvoiceUrl(p.InvoiceKey),
    };

    /// Every month an accepted seat owes, oldest first.
    public static IEnumerable<Fee> Fees(Application a, IEnumerable<DateTime> pickups, DateOnly today) =>
        a.RespondedAt is null ? []
            : Billing.MonthsOwed(a.RespondedAt.Value, a.Route.PricingType, BillingPeriod.Current()).Select(m => Fee(a, m.Year, m.Month, pickups, today));

    /// One month's fee for a seat. Needs the seat's route and that month's payment; pickups are the month's "picked up" times.
    public static Fee Fee(Application a, int year, int month, IEnumerable<DateTime> pickups, DateOnly today)
    {
        var payment = a.Payments.FirstOrDefault(p => p.BillingYear == year && p.BillingMonth == month);
        var (start, end) = Billing.MonthUtc(year, month);
        int? days = a.Route.PricingType == PricingType.Daily ? Billing.DaysRidden(pickups.Where(t => t >= start && t < end)) : null;
        var dueOn = Billing.DueOn(year, month, a.PaymentDay);
        var status = Billing.FeeStatus(payment?.Status, !Billing.Payable(a.Route, year, month), dueOn, today);
        return new Fee(year, month, payment?.Amount ?? Billing.Fee(a.Route, days ?? 0), days, dueOn, status,
            status == "Overdue" ? today.DayNumber - dueOn.DayNumber : null, payment is null ? null : Payment(payment));
    }
}
