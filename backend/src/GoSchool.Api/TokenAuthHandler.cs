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
        if (user.Status is AccountStatus.Suspended or AccountStatus.Rejected) return AuthenticateResult.Fail("Account disabled");

        var identity = new ClaimsIdentity(
        [
            new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
            new Claim(ClaimTypes.Role, user.Role.ToString()),
            new Claim("status", user.Status.ToString()),
        ], SchemeName);
        return AuthenticateResult.Success(new AuthenticationTicket(new ClaimsPrincipal(identity), SchemeName));
    }
}
