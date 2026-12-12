namespace GoSchool.Api.Models;

public class User
{
    public int Id { get; set; }
    public UserRole Role { get; set; }
    public string FullName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string PasswordHash { get; set; } = string.Empty;
    public string PhoneNumber { get; set; } = string.Empty;
    public string? WhatsAppNumber { get; set; } // empty means the phone number is the WhatsApp number
    public AccountStatus Status { get; set; } = AccountStatus.Active;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    public bool EmailVerified { get; set; }
    public ICollection<Session> Sessions { get; set; } = new List<Session>();

    // Emailed OTP, used for forgot-password and for verifying the email address: stored hashed, short-lived, and locked after too many wrong guesses
    public string? ResetCodeHash { get; set; }
    public DateTime? ResetCodeExpiresAt { get; set; }
    public int ResetCodeAttempts { get; set; }

    // Parent-only home location
    public string? HomeAddress { get; set; }
    public double? HomeLatitude { get; set; }
    public double? HomeLongitude { get; set; }

    // Driver-only bank details
    public string? BankName { get; set; }
    public string? BankBranch { get; set; }
    public string? BankAccountNumber { get; set; }

    // Driver-only: last day covered by an approved GoSchool subscription payment
    public DateOnly? PaidUntil { get; set; }

    public Vehicle? Vehicle { get; set; }
    public ICollection<Student> Students { get; set; } = new List<Student>();
    public ICollection<DriverRoute> Routes { get; set; } = new List<DriverRoute>();
    public ICollection<DriverSubscription> Subscriptions { get; set; } = new List<DriverSubscription>();
}
