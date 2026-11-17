namespace GoSchool.Api.Models;

public enum TripEventType
{
    PickedUp,
    DroppedOff
}

/// The driver marking a student as picked up or dropped off.
public class TripEvent
{
    public int Id { get; set; }
    public int ApplicationId { get; set; }
    public Application Application { get; set; } = null!;
    public TripEventType Type { get; set; }
    public DateTime At { get; set; } = DateTime.UtcNow;
}
