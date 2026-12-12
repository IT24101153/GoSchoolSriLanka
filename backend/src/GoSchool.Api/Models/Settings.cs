namespace GoSchool.Api.Models;

/// GoSchool's own details, kept in one row (Id 1) so the admin can change them from the portal.
public class Settings
{
    public int Id { get; set; }
    public decimal SubscriptionPrice { get; set; } = 1500;
    public string? WhatsAppNumber { get; set; }
    public string? BankDetails { get; set; }
}
