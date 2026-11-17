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
public class AuthController(GoSchoolDbContext db, IPasswordHasher<User> hasher, EmailSender email, ILogger<AuthController> logger) : ControllerBase
{
    private static readonly TimeSpan ResetCodeLifetime = TimeSpan.FromMinutes(10);
    private const int MaxResetAttempts = 5;

    // Always answers the same way, so the endpoint cannot be used to find out which emails are registered.
    [HttpPost("forgot-password")]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest req)
    {
        var address = Normalize(req.Email);
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == address);
        // At most one code a minute per account, so the endpoint cannot be used to flood an inbox.
        var sentRecently = user?.ResetCodeExpiresAt > DateTime.UtcNow + ResetCodeLifetime - TimeSpan.FromMinutes(1);
        if (user is not null && !sentRecently)
        {
            var code = RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6");
            user.ResetCodeHash = hasher.HashPassword(user, code);
            user.ResetCodeExpiresAt = DateTime.UtcNow + ResetCodeLifetime;
            user.ResetCodeAttempts = 0;
            await db.SaveChangesAsync();
            try
            {
                await email.SendAsync(user.Email, "Your GoSchool password reset code",
                    $"Your GoSchool password reset code is {code}. It expires in 10 minutes.\n\nIf you did not ask for this, you can ignore this email.");
            }
            catch (Exception e)
            {
                logger.LogError(e, "Could not send reset code to user {UserId}", user.Id);
            }
        }
        return Ok(new { message = "If that email is registered, a reset code has been sent." });
    }

    [HttpPost("reset-password")]
    public async Task<IActionResult> ResetPassword(ResetPasswordRequest req)
    {
        var address = Normalize(req.Email);
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == address);
        var usable = user?.ResetCodeHash is not null && user.ResetCodeExpiresAt > DateTime.UtcNow && user.ResetCodeAttempts < MaxResetAttempts;
        if (!usable || hasher.VerifyHashedPassword(user!, user!.ResetCodeHash!, req.Code.Trim()) == PasswordVerificationResult.Failed)
        {
            if (usable)
            {
                user!.ResetCodeAttempts++;
                await db.SaveChangesAsync();
            }
            return BadRequest(new { message = "Invalid or expired code. Request a new one." });
        }

        user.PasswordHash = hasher.HashPassword(user, req.NewPassword);
        user.ResetCodeHash = null;
        user.ResetCodeExpiresAt = null;
        user.ApiToken = null; // sign out every device that was using the old password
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
        await db.SaveChangesAsync();
        return Ok(new { message = "Password changed" });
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
            ApiToken = Tokens.New(),
            Vehicle = new Vehicle
            {
                RegistrationNumber = req.RegistrationNumber,
                Capacity = req.Capacity,
                PhotoUrls = req.PhotoUrls ?? [],
            },
        };
        user.PasswordHash = hasher.HashPassword(user, req.Password);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return Ok(Session(user));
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
            ApiToken = Tokens.New(),
        };
        user.PasswordHash = hasher.HashPassword(user, req.Password);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return Ok(Session(user));
    }

    [HttpPost("login")]
    public async Task<IActionResult> Login(LoginRequest req)
    {
        var email = Normalize(req.Email);
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email);
        if (user is null || hasher.VerifyHashedPassword(user, user.PasswordHash, req.Password) == PasswordVerificationResult.Failed)
            return Unauthorized(new { message = "Invalid email or password" });
        if (user.Status is AccountStatus.Suspended or AccountStatus.Rejected)
            return StatusCode(StatusCodes.Status403Forbidden, new { message = $"Account is {user.Status}" });

        user.ApiToken = Tokens.New();
        await db.SaveChangesAsync();
        return Ok(Session(user));
    }

    [Authorize]
    [HttpGet("me")]
    public async Task<IActionResult> Me()
    {
        var user = await db.Users.Include(u => u.Vehicle).FirstAsync(u => u.Id == User.UserId());
        return Ok(new { user = Dto.User(user), vehicle = user.Vehicle is null ? null : Dto.Vehicle(user.Vehicle) });
    }

    [Authorize]
    [HttpPost("logout")]
    public async Task<IActionResult> Logout()
    {
        var user = await db.Users.FirstAsync(u => u.Id == User.UserId());
        user.ApiToken = null;
        await db.SaveChangesAsync();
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

    private static object Session(User user) => new { token = user.ApiToken, user = Dto.User(user) };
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

public record ChangePasswordRequest(string CurrentPassword, [MinLength(6)] string NewPassword);

public record VehiclePhotosRequest(List<string> PhotoUrls);
