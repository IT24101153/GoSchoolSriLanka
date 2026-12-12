namespace GoSchool.Api.Models;

/// One subscription payment from a driver to GoSchool: a receipt waiting for the admin, or an approved 30 days.
public class DriverSubscription
{
    public int Id { get; set; }

    public int DriverId { get; set; }
    public User Driver { get; set; } = null!;

    public decimal Amount { get; set; }
    public PaymentMethod Method { get; set; } = PaymentMethod.Bank;
    public PaymentStatus Status { get; set; } = PaymentStatus.Pending;
    public string? SlipImageUrl { get; set; }
    public DateTime SubmittedAt { get; set; } = DateTime.UtcNow;

    // Set on approval
    public DateTime? PaidAt { get; set; }
    public DateOnly? CoversFrom { get; set; }
    public DateOnly? CoversTo { get; set; }
    public string? InvoiceKey { get; set; }
}
