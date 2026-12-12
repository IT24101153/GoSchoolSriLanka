using System.Security.Claims;
using System.Security.Cryptography;
using GoSchool.Api.Data;
using GoSchool.Api.Models;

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
        r.Id, r.Name, r.PricePerDay, r.PricePerMonth,
        stops = r.Stops.OrderBy(s => s.Sequence).Select(Stop),
    };

    public static object Payment(Payment p) => new
    {
        p.Id, p.ApplicationId, p.BillingYear, p.BillingMonth, p.Amount, p.Method, p.Status, p.SlipImageUrl, p.PaidAt,
    };
}
