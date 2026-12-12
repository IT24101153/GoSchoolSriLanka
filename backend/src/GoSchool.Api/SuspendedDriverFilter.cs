using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace GoSchool.Api;

/// Marks what a suspended driver may still use: their account, uploads, notifications and paying their subscription.
[AttributeUsage(AttributeTargets.Class | AttributeTargets.Method)]
public sealed class AllowSuspendedAttribute : Attribute;

/// A suspended driver stays logged in so the app can show them how to pay; everything else answers 403 with code "suspended".
public sealed class SuspendedDriverFilter : IAuthorizationFilter
{
    public void OnAuthorization(AuthorizationFilterContext context)
    {
        var user = context.HttpContext.User;
        if (!user.IsInRole("Driver") || user.FindFirstValue("status") != "Suspended") return;
        if (context.ActionDescriptor.EndpointMetadata.OfType<AllowSuspendedAttribute>().Any()) return;
        context.Result = new ObjectResult(new
        {
            message = "Your GoSchool membership is suspended. Pay your subscription to use the app again.",
            code = "suspended",
        }) { StatusCode = StatusCodes.Status403Forbidden };
    }
}
