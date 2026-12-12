using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using GoSchool.Api.Data;
using GoSchool.Api.Models;
using GoSchool.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GoSchool.Api.Controllers;

[ApiController]
[Route("api/auth")]
[AllowSuspended]
public class AuthController(GoSchoolDbContext db, IPasswordHasher<User> hasher, EmailSender email, ILogger<AuthController> logger) : ControllerBase
{
    private static readonly TimeSpan ResetCodeLifetime = TimeSpan.FromMinutes(10);
    private const int MaxResetAttempts = 5;

    /// Stores a fresh 6-digit code on the user and emails it. Returns false when one was sent under a minute ago.
    private async Task<bool> SendCode(User user, string subject, string purpose)
    {
        // At most one code a minute per account, so the endpoints cannot be used to flood an inbox.
        if (user.ResetCodeExpiresAt > DateTime.UtcNow + ResetCodeLifetime - TimeSpan.FromMinutes(1)) return false;
        var code = RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6");
        user.ResetCodeHash = hasher.HashPassword(user, code);
        user.ResetCodeExpiresAt = DateTime.UtcNow + ResetCodeLifetime;
        user.ResetCodeAttempts = 0;
        await db.SaveChangesAsync();
        try
        {
            await email.SendAsync(user.Email, subject,
                $"Your GoSchool code to {purpose} is {code}. It expires in 10 minutes.\n\nIf you did not ask for this, you can ignore this email.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Could not email a code to user {UserId}", user.Id);
        }
        return true;
    }

    /// True when [code] is the user's live code; the code is single-use and locks after too many wrong guesses.
    private async Task<bool> RedeemCode(User? user, string code)
    {
        if (user?.ResetCodeHash is null || user.ResetCodeExpiresAt <= DateTime.UtcNow || user.ResetCodeAttempts >= MaxResetAttempts) return false;
        if (hasher.VerifyHashedPassword(user, user.ResetCodeHash, code.Trim()) == PasswordVerificationResult.Failed)
        {
            user.ResetCodeAttempts++;
            await db.SaveChangesAsync();
            return false;
        }
        user.ResetCodeHash = null;
        user.ResetCodeExpiresAt = null;
        return true;
    }

    private IActionResult BadCode() => BadRequest(new { message = "Invalid or expired code. Request a new one." });

    // Always answers the same way, so the endpoint cannot be used to find out which emails are registered.
    [HttpPost("forgot-password")]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest req)
    {
        var address = Normalize(req.Email);
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == address);
        if (user is not null) await SendCode(user, "Your GoSchool password reset code", "reset your password");
        return Ok(new { message = "If that email is registered, a reset code has been sent." });
    }

    [HttpPost("reset-password")]
    public async Task<IActionResult> ResetPassword(ResetPasswordRequest req)
    {
        var address = Normalize(req.Email);
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == address);
        if (!await RedeemCode(user, req.Code)) return BadCode();

        user!.PasswordHash = hasher.HashPassword(user, req.NewPassword);
        user.EmailVerified = true; // the code proves the inbox is theirs
        db.Sessions.RemoveRange(db.Sessions.Where(s => s.UserId == user.Id)); // sign out every device that was using the old password
        await db.SaveChangesAsync();
        return Ok(new { message = "Password updated. Log in with your new password." });
    }

    [Authorize]
    [HttpPost("change-password")]
    public async Task<IActionResult> ChangePassword(ChangePasswordRequest req)
    {
        var user = await db.Users.FirstAsync(u => u.Id == User.UserId());
        if (hasher.VerifyHashedPassword(user, user.PasswordHash, req.CurrentPassword) == PasswordVerificationResult.Failed)
            return BadRequest(new { message = "Current password is incorrect" });
        user.PasswordHash = hasher.HashPassword(user, req.NewPassword);
        var current = Request.BearerToken();
        db.Sessions.RemoveRange(db.Sessions.Where(s => s.UserId == user.Id && s.Token != current)); // other devices must log in again
        await db.SaveChangesAsync();
        return Ok(new { message = "Password changed" });
    }

    [Authorize]
    [HttpPost("verify-email/send")]
    public async Task<IActionResult> SendVerification()
    {
        var user = await db.Users.FirstAsync(u => u.Id == User.UserId());
        if (user.EmailVerified) return Conflict(new { message = "Email is already verified" });
        if (!await SendCode(user, "Verify your GoSchool email", "verify your email"))
            return StatusCode(StatusCodes.Status429TooManyRequests, new { message = "A code was just sent. Wait a minute before asking for another." });
        return Ok(new { message = $"We sent a 6-digit code to {user.Email}." });
    }

    [Authorize]
    [HttpPost("verify-email")]
    public async Task<IActionResult> VerifyEmail(VerifyEmailRequest req)
    {
        var user = await db.Users.FirstAsync(u => u.Id == User.UserId());
        if (!await RedeemCode(user, req.Code)) return BadCode();
        user.EmailVerified = true;
        await db.SaveChangesAsync();
        return Ok(Dto.User(user));
    }

    [Authorize]
    [HttpPut("profile")]
    public async Task<IActionResult> UpdateProfile(ProfileRequest req)
    {
        var user = await db.Users.FirstAsync(u => u.Id == User.UserId());
        // Van search measures distance from the parent's home, so a parent can never be left without one.
        if (user.Role == UserRole.Parent && (string.IsNullOrWhiteSpace(req.HomeAddress) || req.HomeLatitude is null || req.HomeLongitude is null))
            return BadRequest(new { message = "Home address and location are required" });
        user.FullName = req.FullName.Trim();
        user.PhoneNumber = req.PhoneNumber.Trim();
        user.WhatsAppNumber = string.IsNullOrWhiteSpace(req.WhatsAppNumber) ? null : req.WhatsAppNumber.Trim();
        if (user.Role == UserRole.Parent)
        {
            user.HomeAddress = req.HomeAddress;
            user.HomeLatitude = req.HomeLatitude;
            user.HomeLongitude = req.HomeLongitude;
        }
        await db.SaveChangesAsync();
        return Ok(Dto.User(user));
    }

    [HttpPost("register/driver")]
    public async Task<IActionResult> RegisterDriver(RegisterDriverRequest req)
    {
        var email = Normalize(req.Email);
        if (await db.Users.AnyAsync(u => u.Email == email)) return Conflict(new { message = "Email already registered" });

        var user = new User
        {
            Role = UserRole.Driver,
            Status = AccountStatus.Pending,
            FullName = req.FullName,
            Email = email,
            PhoneNumber = req.PhoneNumber,
            BankName = req.BankName,
            BankBranch = req.BankBranch,
            BankAccountNumber = req.BankAccountNumber,
            Vehicle = new Vehicle
            {
                RegistrationNumber = req.RegistrationNumber,
                Capacity = req.Capacity,
                PhotoUrls = req.PhotoUrls ?? [],
            },
        };
        user.PasswordHash = hasher.HashPassword(user, req.Password);
        db.Users.Add(user);
        return Ok(await StartSession(user));
    }

    [HttpPost("register/parent")]
    public async Task<IActionResult> RegisterParent(RegisterParentRequest req)
    {
        var email = Normalize(req.Email);
        if (await db.Users.AnyAsync(u => u.Email == email)) return Conflict(new { message = "Email already registered" });

        var user = new User
        {
            Role = UserRole.Parent,
            FullName = req.FullName,
            Email = email,
            PhoneNumber = req.PhoneNumber,
            HomeAddress = req.HomeAddress,
            HomeLatitude = req.HomeLatitude,
            HomeLongitude = req.HomeLongitude,
        };
        user.PasswordHash = hasher.HashPassword(user, req.Password);
        db.Users.Add(user);
        return Ok(await StartSession(user));
    }

    [HttpPost("login")]
    public async Task<IActionResult> Login(LoginRequest req)
    {
        var email = Normalize(req.Email);
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email);
        if (user is null || hasher.VerifyHashedPassword(user, user.PasswordHash, req.Password) == PasswordVerificationResult.Failed)
            return Unauthorized(new { message = "Invalid email or password" });
        if (TokenAuthHandler.Disabled(user))
            return StatusCode(StatusCodes.Status403Forbidden, new { message = $"Account is {user.Status}" });

        return Ok(await StartSession(user));
    }

    [Authorize]
    [HttpGet("me")]
    public async Task<IActionResult> Me()
    {
        var user = await db.Users.Include(u => u.Vehicle).FirstAsync(u => u.Id == User.UserId());
        return Ok(new
        {
            user = Dto.User(user),
            vehicle = user.Vehicle is null ? null : Dto.Vehicle(user.Vehicle),
            home = new { user.HomeAddress, user.HomeLatitude, user.HomeLongitude },
        });
    }

    [Authorize]
    [HttpPost("logout")]
    public async Task<IActionResult> Logout()
    {
        var token = Request.BearerToken();
        await db.Sessions.Where(s => s.Token == token).ExecuteDeleteAsync(); // only this device
        return NoContent();
    }

    // Drivers register before they have a token, so vehicle photos are attached right after sign-up.
    [Authorize(Roles = "Driver")]
    [HttpPut("vehicle-photos")]
    public async Task<IActionResult> SetVehiclePhotos(VehiclePhotosRequest req)
    {
        var vehicle = await db.Vehicles.FirstAsync(v => v.DriverId == User.UserId());
        vehicle.PhotoUrls = req.PhotoUrls;
        await db.SaveChangesAsync();
        return Ok(Dto.Vehicle(vehicle));
    }

    private static string Normalize(string email) => email.Trim().ToLowerInvariant();

    private async Task<object> StartSession(User user)
    {
        var session = new Session { User = user, Token = Tokens.New() };
        db.Sessions.Add(session);
        await db.SaveChangesAsync();
        return new { token = session.Token, user = Dto.User(user) };
    }
}

public record RegisterDriverRequest(
    string FullName,
    [EmailAddress] string Email,
    [MinLength(6)] string Password,
    string PhoneNumber,
    string RegistrationNumber,
    [Range(1, 100)] int Capacity,
    List<string>? PhotoUrls,
    string? BankName,
    string? BankBranch,
    string? BankAccountNumber);

public record RegisterParentRequest(
    string FullName,
    [EmailAddress] string Email,
    [MinLength(6)] string Password,
    string PhoneNumber,
    string HomeAddress,
    [Range(-90, 90)] double HomeLatitude,
    [Range(-180, 180)] double HomeLongitude);

public record LoginRequest(string Email, string Password);

public record ForgotPasswordRequest(string Email);

public record ResetPasswordRequest(string Email, string Code, [MinLength(6)] string NewPassword);

public record VerifyEmailRequest(string Code);

public record ProfileRequest(
    [MinLength(1)] string FullName,
    [MinLength(1)] string PhoneNumber,
    string? HomeAddress,
    [Range(-90, 90)] double? HomeLatitude,
    [Range(-180, 180)] double? HomeLongitude,
    string? WhatsAppNumber = null);

public record ChangePasswordRequest(string CurrentPassword, [MinLength(6)] string NewPassword);

public record VehiclePhotosRequest(List<string> PhotoUrls);
