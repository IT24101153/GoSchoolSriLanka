using System.Security.Claims;
using System.Text.Encodings.Web;
using GoSchool.Api.Data;
using GoSchool.Api.Models;
using Microsoft.AspNetCore.Authentication;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace GoSchool.Api;

public class TokenAuthHandler(
    IOptionsMonitor<AuthenticationSchemeOptions> options,
    ILoggerFactory logger,
    UrlEncoder encoder,
    GoSchoolDbContext db)
    : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
{
    public const string SchemeName = "Token";

    protected override async Task<AuthenticateResult> HandleAuthenticateAsync()
    {
        var token = Request.BearerToken();
        if (token is null) return AuthenticateResult.NoResult();

        var user = await db.Sessions.AsNoTracking().Where(s => s.Token == token).Select(s => s.User).FirstOrDefaultAsync();
        if (user is null) return AuthenticateResult.Fail("Invalid token");
        if (Disabled(user)) return AuthenticateResult.Fail("Account disabled");

        var identity = new ClaimsIdentity(
        [
            new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new Claim(ClaimTypes.Role, user.Role.ToString()),
            new Claim("status", user.Status.ToString()),
        ], SchemeName);
        return AuthenticateResult.Success(new AuthenticationTicket(new ClaimsPrincipal(identity), SchemeName));
    }

    /// Suspended drivers keep their session so the app can ask them to pay; suspended parents and rejected accounts are locked out.
    public static bool Disabled(User user) =>
        user.Status == AccountStatus.Rejected || (user.Status == AccountStatus.Suspended && user.Role != UserRole.Driver);
}
