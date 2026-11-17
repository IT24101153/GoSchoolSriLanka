namespace GoSchool.Api.Models;

/// A parent's rating of a driver; one per parent and driver, editable.
public class Review
{
    public int Id { get; set; }
    public int DriverId { get; set; }
    public User Driver { get; set; } = null!;
    public int ParentId { get; set; }
    public User Parent { get; set; } = null!;
    public int Rating { get; set; }
    public string? Comment { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
