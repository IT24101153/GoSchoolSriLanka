namespace GoSchool.Api.Models;

/// One signed-in device. A user can hold several, so logging in on a new phone keeps the others signed in.
public class Session
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public User User { get; set; } = null!;
    public string Token { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
