#:project src/GoSchool.Api/GoSchool.Api.csproj
// The date and money rules, checked without a database: `cd backend && dotnet run checks.cs`.
using GoSchool.Api;
using GoSchool.Api.Models;

static DateOnly D(int y, int m, int d) => new(y, m, d);
var failures = 0;
void Check(string what, object? actual, object? expected)
{
    if (Equals(actual, expected)) return;
    failures++;
    Console.WriteLine($"FAIL {what}: got {actual}, expected {expected}");
}

// 30 days, inclusive; late payers pay from their old date; early payments stack; a suspension restarts the clock.
Check("first payment", Billing.NextCover(null, false, D(2026, 12, 15)), (D(2026, 12, 15), D(2027, 1, 13)));
Check("late payer", Billing.NextCover(D(2026, 12, 10), false, D(2026, 12, 20)), (D(2026, 12, 11), D(2027, 1, 9)));
Check("early payer", Billing.NextCover(D(2027, 1, 10), false, D(2027, 1, 2)), (D(2027, 1, 11), D(2027, 2, 9)));
Check("after suspension", Billing.NextCover(D(2026, 12, 10), true, D(2026, 12, 20)), (D(2026, 12, 20), D(2027, 1, 18)));

// A month's fee is due on the payment day of the month after it.
Check("due in February", Billing.DueOn(2027, 1, 28), D(2027, 2, 28));
Check("due across the year", Billing.DueOn(2026, 12, 5), D(2027, 1, 5));
Check("payment day capped at 28", Billing.PaymentDay(new DateTime(2027, 1, 31, 10, 0, 0, DateTimeKind.Utc)), 28);
Check("payment day in Colombo", Billing.PaymentDay(new DateTime(2026, 12, 14, 20, 0, 0, DateTimeKind.Utc)), 15);

Check("local number", Billing.WhatsApp("0771234567"), "94771234567");
Check("spaced international number", Billing.WhatsApp("+94 77 123 4567"), "94771234567");
Check("number without the 0", Billing.WhatsApp("771234567"), "94771234567");
Check("no number", Billing.WhatsApp(null), "");

var colomboDay = new DateTime(2026, 12, 14, 1, 0, 0, DateTimeKind.Utc); // 06:30 in Colombo
Check("days ridden", Billing.DaysRidden([colomboDay, colomboDay.AddHours(8), colomboDay.AddDays(1)]), 2);
Check("daily fee", Billing.Fee(new DriverRoute { PricingType = PricingType.Daily, PricePerDay = 800, PricePerMonth = 15000 }, 12), 9600m);
Check("monthly fee", Billing.Fee(new DriverRoute { PricingType = PricingType.Monthly, PricePerDay = 800, PricePerMonth = 15000 }, 0), 15000m);

// A seat owes every month from the one it was accepted in; a daily route's current month is still being counted.
var octoberSeat = new DateTime(2026, 10, 15, 4, 0, 0, DateTimeKind.Utc);
Check("monthly months owed", string.Join(",", Billing.MonthsOwed(octoberSeat, PricingType.Monthly, (2026, 12))), "(2026, 10),(2026, 11),(2026, 12)");
Check("daily months owed", string.Join(",", Billing.MonthsOwed(octoberSeat, PricingType.Daily, (2026, 12))), "(2026, 10),(2026, 11)");
Check("new daily seat owes nothing yet", Billing.MonthsOwed(new DateTime(2026, 12, 2, 4, 0, 0, DateTimeKind.Utc), PricingType.Daily, (2026, 12)).Count, 0);
Check("seat across the new year", string.Join(",", Billing.MonthsOwed(new DateTime(2026, 12, 2, 4, 0, 0, DateTimeKind.Utc), PricingType.Monthly, (2027, 1))), "(2026, 12),(2027, 1)");

var due = D(2027, 1, 5);
Check("not due yet", Billing.FeeStatus(null, false, due, D(2027, 1, 4)), "Due");
Check("due today", Billing.FeeStatus(null, false, due, due), "Due");
Check("late", Billing.FeeStatus(null, false, due, D(2027, 1, 8)), "Overdue");
Check("still counting", Billing.FeeStatus(null, true, due, D(2026, 12, 20)), "Counting");
Check("waiting for the driver", Billing.FeeStatus(PaymentStatus.Pending, false, due, D(2027, 1, 8)), "Waiting");
Check("paid", Billing.FeeStatus(PaymentStatus.Completed, false, due, D(2027, 1, 8)), "Paid");

var today = Billing.Today();
User Driver(AccountStatus status, DateOnly? paidUntil) => new() { Role = UserRole.Driver, Status = status, PaidUntil = paidUntil };
Check("paid up", Billing.State(Driver(AccountStatus.Active, today), today), new SubscriptionState("Active", today, null));
Check("overdue", Billing.State(Driver(AccountStatus.Active, today.AddDays(-3)), today), new SubscriptionState("NotActive", today.AddDays(-3), 3));
Check("never paid", Billing.State(Driver(AccountStatus.Active, null), today), new SubscriptionState("NotActive", null, null));
Check("suspended", Billing.State(Driver(AccountStatus.Suspended, today), today).Status, "Suspended");

Check("invoice keys are 32 hex characters", Billing.InvoiceKey().Length, 32);
Check("invoice keys differ", Billing.InvoiceKey() == Billing.InvoiceKey(), false);

if (failures > 0) return 1;
Console.WriteLine("all checks passed");
return 0;
