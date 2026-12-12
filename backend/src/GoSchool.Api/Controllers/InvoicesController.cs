using System.Globalization;
using System.Text.Encodings.Web;
using GoSchool.Api.Data;
using GoSchool.Api.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GoSchool.Api.Controllers;

/// One printable page per completed payment, opened by its unguessable key so it can be shared as a link.
[ApiController]
[Route("invoices")]
[AllowAnonymous]
public class InvoicesController(GoSchoolDbContext db) : ControllerBase
{
    private static readonly CultureInfo En = CultureInfo.GetCultureInfo("en-GB");

    [HttpGet("{key}")]
    public async Task<IActionResult> Show(string key)
    {
        var sub = await db.DriverSubscriptions.Include(s => s.Driver)
            .FirstOrDefaultAsync(s => s.InvoiceKey == key && s.Status == PaymentStatus.Completed);
        if (sub is not null)
        {
            return Page(
                number: $"GS-{BillingPeriod.ToColombo(sub.PaidAt!.Value).Year}-{sub.Id:D5}",
                paidAt: sub.PaidAt.Value,
                from: ("GoSchool Sri Lanka", "School van platform"),
                to: (sub.Driver.FullName, $"{sub.Driver.PhoneNumber} · {sub.Driver.Email}"),
                item: "GoSchool driver subscription, 30 days",
                detail: $"{sub.CoversFrom:d MMM yyyy} to {sub.CoversTo:d MMM yyyy}",
                amount: sub.Amount,
                method: sub.Method);
        }

        var pay = await db.Payments
            .Include(p => p.Application).ThenInclude(a => a.Student).ThenInclude(s => s.Parent)
            .Include(p => p.Application).ThenInclude(a => a.Route).ThenInclude(r => r.Driver)
            .FirstOrDefaultAsync(p => p.InvoiceKey == key && p.Status == PaymentStatus.Completed);
        if (pay is null) return NotFound();

        var route = pay.Application.Route;
        var month = new DateTime(pay.BillingYear, pay.BillingMonth, 1).ToString("MMMM yyyy", En);
        var detail = $"{route.Name}, {month}";
        if (route.PricingType == PricingType.Daily)
        {
            var (start, end) = Billing.MonthUtc(pay.BillingYear, pay.BillingMonth);
            var pickups = await db.TripEvents
                .Where(e => e.ApplicationId == pay.ApplicationId && e.Type == TripEventType.PickedUp && e.At >= start && e.At < end)
                .Select(e => e.At).ToListAsync();
            detail += $" · {Billing.DaysRidden(pickups)} days × {Money(route.PricePerDay)}";
        }
        return Page(
            number: $"HF-{BillingPeriod.ToColombo(pay.PaidAt!.Value).Year}-{pay.Id:D5}",
            paidAt: pay.PaidAt.Value,
            from: (route.Driver.FullName, $"School van driver · {route.Driver.PhoneNumber}"),
            to: (pay.Application.Student.Parent.FullName, pay.Application.Student.Parent.PhoneNumber),
            item: $"School van fee for {pay.Application.Student.Name}",
            detail: detail,
            amount: pay.Amount,
            method: pay.Method);
    }

    private static string Money(decimal amount) => $"LKR {amount.ToString("#,0.##", En)}";

    private ContentResult Page(string number, DateTime paidAt, (string Name, string Line) from, (string Name, string Line) to,
        string item, string detail, decimal amount, PaymentMethod method)
    {
        static string E(string text) => HtmlEncoder.Default.Encode(text);
        var paid = BillingPeriod.ToColombo(paidAt).ToString("d MMMM yyyy", En);
        var html = $$"""
            <!DOCTYPE html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta name="robots" content="noindex">
            <title>Invoice {{E(number)}}</title>
            <style>
              @page { size: A4; margin: 18mm; }
              * { box-sizing: border-box; }
              body { margin: 0; padding: 24px; background: #f4f7fc; color: #142033; font: 16px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
              main { max-width: 720px; margin: 0 auto; padding: 32px; background: #fff; border-radius: 16px; box-shadow: 0 1px 3px #0001; }
              header { display: flex; justify-content: space-between; align-items: flex-start; gap: 16px; }
              header img { width: 64px; height: 64px; }
              h1 { margin: 0; font-size: 28px; }
              .muted { color: #5a6b82; }
              .paid { display: inline-block; margin-top: 8px; padding: 4px 12px; border: 2px solid #12805c; border-radius: 8px; color: #12805c; font-weight: 700; letter-spacing: .08em; }
              .parties { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin: 32px 0; }
              .parties h2, th { margin: 0 0 4px; font-size: 13px; font-weight: 600; text-transform: uppercase; letter-spacing: .05em; color: #5a6b82; }
              table { width: 100%; border-collapse: collapse; }
              th, td { padding: 12px 0; text-align: left; vertical-align: top; border-bottom: 1px solid #e3e9f2; }
              .amount { text-align: right; white-space: nowrap; }
              tfoot td { border: 0; font-size: 20px; font-weight: 700; }
              button { margin-top: 24px; padding: 12px 20px; border: 0; border-radius: 12px; background: #1746b5; color: #fff; font: inherit; font-weight: 600; cursor: pointer; }
              @media (max-width: 560px) { main { padding: 20px; } .parties { grid-template-columns: 1fr; } }
              @media print { body { padding: 0; background: #fff; } main { box-shadow: none; padding: 0; } button { display: none; } }
            </style>
            </head>
            <body>
            <main>
              <header>
                <div>
                  <h1>Invoice</h1>
                  <div class="muted">{{E(number)}} · Paid on {{E(paid)}}</div>
                  <div class="paid">PAID</div>
                </div>
                <img src="/logo.png" alt="GoSchool">
              </header>
              <section class="parties">
                <div><h2>From</h2><strong>{{E(from.Name)}}</strong><div class="muted">{{E(from.Line)}}</div></div>
                <div><h2>Paid by</h2><strong>{{E(to.Name)}}</strong><div class="muted">{{E(to.Line)}}</div></div>
              </section>
              <table>
                <thead><tr><th>Description</th><th class="amount">Amount</th></tr></thead>
                <tbody><tr><td>{{E(item)}}<div class="muted">{{E(detail)}}</div><div class="muted">Paid by {{(method == PaymentMethod.Bank ? "bank transfer" : "cash")}}</div></td><td class="amount">{{E(Money(amount))}}</td></tr></tbody>
                <tfoot><tr><td>Total</td><td class="amount">{{E(Money(amount))}}</td></tr></tfoot>
              </table>
              <button type="button" onclick="print()">Print or save as PDF</button>
            </main>
            </body>
            </html>
            """;
        return Content(html, "text/html; charset=utf-8");
    }
}
