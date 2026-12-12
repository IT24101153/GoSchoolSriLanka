# Subscriptions, parent fees, WhatsApp and invoices: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Drivers renew a 30-day GoSchool subscription with a receipt the admin approves, parents owe monthly or day-counted fees by a payment day, everyone can WhatsApp each other, and every payment has a shareable invoice.

**Architecture:** The date and money rules live as pure functions in one `Billing` class in `Helpers.cs`, checked by a one-file C# check. The controllers apply them and expose new fields and endpoints, and one EF migration reshapes the data. The portal and the app consume those endpoints. Invoices are server-rendered HTML pages reached by an unguessable key.

**Tech Stack:**
- ASP.NET Core 10, EF Core with Npgsql, PostgreSQL;
- React 19 with Vite and TypeScript, tested with `node --test`;
- Flutter (Dart 3), with `url_launcher` and `image_picker` already installed.

**Spec:** `docs/superpowers/specs/2026-12-12-driver-subscription-whatsapp-invoices-design.md`

## Global Constraints

- No new packages in any of the three apps.
- **Subscription numbers:** price default `1500` LKR; one payment covers `30` days, inclusive (`CoversTo = CoversFrom + 29 days`).
- **Payment day** is between `1` and `28`; 29, 30 and 31 become `28`.
- **Fee due date:** the payment day of the month after the fee's month.
- **WhatsApp digits:**
  - digits only;
  - a leading `0` becomes `94`;
  - 9 digits starting with `7` get `94` in front;
  - otherwise the digits are kept as typed.
- **Invoice keys:** 128 random bits, URL-safe (`Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant()`); an unknown key gives 404.
- **Invoice numbers:** `GS-<year paid>-<id:D5>` for subscriptions, `HF-<year paid>-<id:D5>` for hire fees.
- **Suspended drivers' 403** has the body `{ "message": "Your GoSchool membership is suspended. Pay your subscription to use the app again.", "code": "suspended" }`.
- **Phone-app text:** every new string goes through `tr()` with Sinhala and Tamil in `translations.dart`. Every notification text the API sends has a template in `serverMessages`; delete templates for texts no longer sent.
- **Dates** are Colombo dates (`Asia/Colombo`); use the existing `BillingPeriod` helpers.
- **Statuses** sent by the API:
  - driver subscription `status`: `"Active" | "NotActive" | "Suspended"`;
  - fee `status`: `"Paid" | "Waiting" | "Counting" | "Due" | "Overdue"`.

## Review Focus

1. **A driver suspended while their app is open** gets a 401, because suspending deletes sessions. Logging in again must land on the suspended screen, not an error. Covered by the smoke test logging in as a suspended driver and calling `/driver/subscription` (200) and `/driver/routes` (403 with `code` = `suspended`).
2. **A daily route in its current month** must not be payable by the parent or recordable as cash. Both answer 409 "Days are still being counted until the month ends". Covered by the smoke test.
3. **A phone number with spaces or `+94`** (`+94 77 123 4567`) must still give `94771234567`. Covered in `checks.cs`.
4. **A month with 28 days and payment day 28** must be due on the 28th of the next month, never an invalid date. Covered in `checks.cs` (February).
5. **An invoice key that exists in neither table** must give 404, not 500. Covered by the smoke test.

---

### Task 1: Billing rules, data model and migration

**Files:**
- Modify: `backend/src/GoSchool.Api/Helpers.cs`
- Modify: `Models/User.cs`, `Models/DriverSubscription.cs`, `Models/Payment.cs`, `Models/DriverRoute.cs`, `Models/Application.cs`, `Models/Enums.cs`
- Create: `Models/Settings.cs`
- Modify: `Data/GoSchoolDbContext.cs`, `Data/DemoData.cs`
- Create: `Data/Migrations/<timestamp>_SubscriptionsFeesInvoices.cs`, generated with `dotnet ef migrations add SubscriptionsFeesInvoices`, then edited for data
- Create: `backend/checks.cs`

**Interfaces:**
- Produces, in `Helpers.cs`:
  - `public static class Billing`:
    - `const int SubscriptionDays = 30`;
    - `DateOnly Today()`;
    - `(DateOnly From, DateOnly To) NextCover(DateOnly? paidUntil, bool restart, DateOnly approvedOn)`;
    - `SubscriptionState State(User driver, DateOnly today)`;
    - `int PaymentDay(DateTime acceptedUtc)`, which clamps the Colombo day to 1–28;
    - `DateOnly DueOn(int year, int month, int paymentDay)`;
    - `decimal Fee(DriverRoute route, int daysRidden)`;
    - `(DateTime StartUtc, DateTime EndUtc) MonthUtc(int year, int month)`;
    - `int DaysRidden(IEnumerable<DateTime> pickedUpUtc)`, counting distinct Colombo dates;
    - `string WhatsApp(string? number)`;
    - `string InvoiceKey()`.
  - `public record SubscriptionState(string Status, DateOnly? PaidUntil, int? DaysOverdue)`. `Status` is `"Active"`, `"NotActive"` or `"Suspended"`. For a driver who has never paid, both `PaidUntil` and `DaysOverdue` are null.
- Produces, models:
  - `Settings { int Id; decimal SubscriptionPrice = 1500; string? WhatsAppNumber; string? BankDetails }`, as `db.Settings` with one row `Id = 1`;
  - `User.WhatsAppNumber string?`, `User.PaidUntil DateOnly?`;
  - `DriverSubscription { Id; DriverId; Driver; decimal Amount; PaymentMethod Method; PaymentStatus Status; string? SlipImageUrl; DateTime SubmittedAt; DateTime? PaidAt; DateOnly? CoversFrom; DateOnly? CoversTo; string? InvoiceKey }`;
  - `Payment.InvoiceKey string?`;
  - `enum PricingType { Monthly, Daily }`, as `DriverRoute.PricingType`;
  - `Application.PaymentDay int` (default 1).
- Unique indexes on both `InvoiceKey` columns. The old `(DriverId, BillingYear, BillingMonth)` index goes.

- [ ] **Step 1: Write `backend/checks.cs`, a file-based app** that starts with `#:project src/GoSchool.Api/GoSchool.Api.csproj` and fails with a non-zero exit on the first wrong result. The cases:
  - `NextCover(null, false, 15 Dec 2026)` == (15 Dec 2026, 13 Jan 2027)
  - `NextCover(10 Dec 2026, false, 20 Dec 2026)` == (11 Dec 2026, 9 Jan 2027): a late payer pays from the old date
  - `NextCover(10 Jan 2027, false, 2 Jan 2027)` == (11 Jan 2027, 9 Feb 2027): early payments stack
  - `NextCover(10 Dec 2026, true, 20 Dec 2026)` == (20 Dec 2026, 18 Jan 2027): restart after suspension
  - `DueOn(2027, 1, 28)` == 28 Feb 2027, and `DueOn(2026, 12, 5)` == 5 Jan 2027
  - `PaymentDay(31 Jan 2027 10:00 UTC)` == 28, and `PaymentDay(14 Dec 2026 20:00 UTC)` == 15 (Colombo is already the 15th)
  - `WhatsApp("0771234567")` == `"94771234567"`, `WhatsApp("+94 77 123 4567")` == `"94771234567"`, `WhatsApp("771234567")` == `"94771234567"`, `WhatsApp(null)` == `""`
  - `DaysRidden` of two pickups on the same Colombo day plus one on the next day == 2
  - `Fee` of a Daily route at 800 per day for 12 days == 9600; `Fee` of a Monthly route at 15000 per month for 0 days == 15000
  - `State`:
    - an Active driver paid until today: `("Active", today, null)`;
    - paid until 3 days ago: `("NotActive", that date, 3)`;
    - never paid: `("NotActive", null, null)`;
    - a Suspended account: `("Suspended", …)`.

- [ ] **Step 2: Run it.** `cd backend && dotnet run checks.cs`. Expected: a build failure, because `Billing` does not exist yet.

- [ ] **Step 3: Implement `Billing` and the model changes, then generate the migration.** Edit the migration's `Up` so the data is carried over before the columns are dropped:
  - set `CoversFrom` to `make_date("BillingYear","BillingMonth",1)` and `CoversTo` to that date + 1 month − 1 day, and `SubmittedAt = COALESCE("PaidAt", now())`, on Completed rows;
  - delete the Pending rows;
  - set `Users."PaidUntil"` to each driver's max `CoversTo`;
  - set the invoice keys on Completed rows of both tables with `replace(gen_random_uuid()::text,'-','')`;
  - set `Applications."PaymentDay"` to `LEAST(EXTRACT(DAY FROM "RespondedAt" AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Colombo'), 28)` where `RespondedAt` is not null;
  - insert the settings row `(1, 1500, NULL, NULL)`.

  Update `DemoData`:
  - the demo driver is paid until 3 days ago (one Completed cash payment covering the 30 days before that, with an invoice key);
  - the demo driver has one Pending receipt payment;
  - the demo seats' payments get invoice keys when Completed.

  Remove `BillingPeriod.SubscriptionStatus` and `Dto.Subscription`, and fix every caller to compile. Task 2 rewrites those endpoints; for now, delete the bodies that no longer compile and leave `return Ok();`.

- [ ] **Step 4: Run the check and apply the migration.** `dotnet run checks.cs` prints `all checks passed`. `dotnet build` succeeds. Starting the API against the local database applies the migration without error.

- [ ] **Step 5: Commit.** `git add backend && git commit -m "Billing rules, data model and migration for subscriptions, fees and invoices"`

### Task 2: API for subscriptions, suspension, settings, WhatsApp and invoices

**Files:**
- Modify: `Controllers/AdminController.cs`, `Controllers/DriverController.cs`, `Controllers/AuthController.cs`, `Controllers/ParentController.cs` (only the WhatsApp fields), `TokenAuthHandler.cs`, `Program.cs`, `Helpers.cs` (the `Dto` class)
- Create: `SuspendedDriverFilter.cs`, `Controllers/InvoicesController.cs`, `wwwroot/logo.png` (a copy of `mobile/assets/logo.png`)
- Test: `backend/smoke.py`

**Interfaces:**
- Consumes: Task 1's `Billing` and models.
- Produces, the DTOs (camelCase JSON):
  - `Dto.User` adds `whatsAppNumber` (the raw value) and `whatsApp` (the digits).
  - `Dto.SubscriptionPayment(DriverSubscription s)`: `{ id, driverId, amount, method, status, slipImageUrl, submittedAt, paidAt, coversFrom, coversTo, invoiceUrl }`. `invoiceUrl` is `"/invoices/{key}"` when Completed, else null.
  - `Dto.State(SubscriptionState s)`: `{ status, paidUntil, daysOverdue }`.
- Produces, the endpoints:
  - `GET /api/admin/settings` and `PUT /api/admin/settings` with `SettingsRequest([Range(0,1_000_000)] decimal SubscriptionPrice, string? WhatsAppNumber, string? BankDetails)`; both return the settings.
  - `GET /api/admin/subscriptions` returns `{ price, drivers: [{ driver, state, waiting }], payments: [{ payment, driver }] }`. `waiting` is the Pending `SubscriptionPayment` or null. Drivers are those with account status Active or Suspended. Payments are the Completed ones, newest first.
  - `POST /api/admin/subscriptions/{id}/approve` uses `NextCover` with `restart: driver is Suspended || PaidUntil is null`. It sets `CoversFrom`, `CoversTo`, `PaidAt`, `InvoiceKey` and `driver.PaidUntil`, makes the account Active if it was Suspended, sends the notification "Your GoSchool payment was approved. You are paid until {d MMM yyyy}." and returns the payment.
  - `POST /api/admin/subscriptions/{id}/reject` deletes the Pending payment, sends "Your GoSchool payment receipt was not accepted. Please contact GoSchool." and returns 204.
  - `POST /api/admin/drivers/{id}/subscription/cash` creates a Completed Cash payment at the current price and approves it the same way.
  - `POST /api/admin/drivers/{id}/remind` sends "Please pay your GoSchool subscription of LKR {price}." and returns 204.
  - `GET /api/admin/dashboard` changes `subscriptions` to `{ active, notActive, suspended, waiting, revenue }`, where `revenue` is the Completed payments whose `PaidAt` falls in this Colombo month.
  - `GET /api/admin/drivers/{id}`: `subscriptions` becomes `{ state, payments: SubscriptionPayment[] }`.
  - `GET /api/driver/subscription` (`[AllowSuspended]`) returns `{ state, price, bankDetails, whatsApp, waiting, payments }`. `whatsApp` is GoSchool's digits, or `""` when no number is set.
  - `POST /api/driver/subscription/payments` (`[AllowSuspended]`) takes `SubscriptionPaymentRequest(string SlipImageUrl)`. It answers 400 "Upload the payment receipt first" when the URL is blank, and 409 "Your last payment is still waiting for approval" when one is Pending. It notifies the admin and returns the payment.
  - `GET /api/driver/me`: `subscription` becomes `Dto.State`.
  - `GET /invoices/{key}` (anonymous, `text/html; charset=utf-8`).
  - The removed endpoints are `admin/subscriptions/generate`, `admin/subscriptions/{id}/mark-paid` and `driver/subscriptions`.
- Produces, suspension:
  - `[AllowSuspended]` is an attribute on controllers or actions.
  - `SuspendedDriverFilter` is registered globally in `AddControllers(o => o.Filters.Add<SuspendedDriverFilter>())`. It returns the 403 from the Global Constraints for a Driver whose `status` claim is `Suspended`, on any action without the attribute.
  - Mark with it: `AuthController`, `UploadsController`, `NotificationsController`, and the two driver subscription actions.
  - Login and `TokenAuthHandler` accept Suspended drivers; Suspended parents and Rejected users stay refused as today.
- Produces, WhatsApp fields:
  - `ProfileRequest` gains `string? WhatsAppNumber`; a blank value is saved as null.
  - Every anonymous object that carries a person's `PhoneNumber` also carries `whatsApp`: `ParentController` (the driver on cards and seats) and `DriverController` (the parent on applications and payments, and `parentWhatsApp` next to `parentPhone` on trip riders).

- [ ] **Step 1: Rewrite the subscription part of `smoke.py`** (today's lines 124–133) to cover:
  - the new driver's `state.status == "NotActive"`;
  - `POST /driver/subscription/payments` with `{"slipImageUrl": ""}` gives 400, and with the uploaded URL gives 200, then 409 when sent again;
  - the admin approves it, and `state.status == "Active"` with `paidUntil == today + 29 days`;
  - `GET invoiceUrl` without a token gives 200 and the body contains `GS-`, and `GET /invoices/nope` gives 404;
  - the admin suspends the driver, and logging in gives 200, `/driver/subscription` gives 200, and `/driver/routes` gives 403 with `code == "suspended"`;
  - after a new receipt and approval, the driver is Active and `/driver/routes` gives 200;
  - `PUT /admin/settings` with a price of 2000 makes `/driver/subscription` show `price == 2000`;
  - `PUT /auth/profile` with `whatsAppNumber: "+94 71 555 0000"` makes `/auth/me` show `whatsApp == "94715550000"`.

  The smoke test's `call` helper adds the base URL with `/api`, so fetch the invoice with `urllib` on `BASE[:-4] + invoiceUrl`.
- [ ] **Step 2: Run it** with the API running on a fresh local database: `python3 -I backend/smoke.py`. Expected: it fails at the first new subscription call.
- [ ] **Step 3: Implement the endpoints, the filter, the DTO fields and the invoice page.** The page is one C# raw string built with `HtmlEncoder.Default.Encode` on every value from the database. It includes the logo `<img src="/logo.png">`, the A4 `@media print` rules, and a print button with `onclick="print()"` that is hidden in print.
- [ ] **Step 4: Run `python3 -I backend/smoke.py` and `dotnet run checks.cs`.** Expected: `smoke test passed` (the script's final print) and `all checks passed`.
- [ ] **Step 5: Commit.** `git commit -m "API: 30-day subscriptions, suspended drivers, settings, WhatsApp numbers, invoices"`

### Task 3: API for parent fees: pricing type, payment day, computed fees and reminders

**Files:**
- Modify: `Controllers/DriverController.cs`, `Controllers/ParentController.cs`, `Controllers/AdminController.cs` (the payments list's `invoiceUrl`), `Helpers.cs` (`Dto.Route`, `Dto.Payment`)
- Test: `backend/smoke.py`

**Interfaces:**
- Consumes: `Billing.DueOn`, `Billing.Fee`, `Billing.MonthUtc`, `Billing.DaysRidden`, `Billing.PaymentDay`, `Billing.InvoiceKey`.
- Produces:
  - **Routes.** `Dto.Route` adds `pricingType`, and `RouteRequest` gains `PricingType PricingType = PricingType.Monthly`.
  - **Payments.** `Dto.Payment` adds `invoiceUrl` (null unless Completed). A key is set when a payment becomes Completed, whether by cash or by confirmation.
  - **One fee.** `object Fee` has the shape `{ year, month, amount, days, dueOn, status, daysOverdue, payment }`. `days` is null on Monthly routes. `payment` is `Dto.Payment` or null. It is built by a private helper in each controller, or a shared `FeeFor(Application a, int year, int month, IReadOnlyList<DateTime> pickups, DateOnly today)` in `Helpers.cs`; the shared helper is preferred.
  - **Seats.** Accepting a seat sets `PaymentDay = Billing.PaymentDay(now)`. `PUT /api/driver/applications/{id}/payment-day` with `PaymentDayRequest([Range(1,28)] int PaymentDay)` returns `{ id, paymentDay }`.
  - **Driver's month.** `GET /api/driver/payments?year&month` gives each item `paymentDay`, `fee`, `pricingType` and `parent.whatsApp`, and includes only seats accepted on or before the month's last day. `amountDue` stays, equal to `fee.amount`.
  - **Recording cash.** `POST /api/driver/payments` uses the computed fee when `Amount` is null. It answers 409 "Days are still being counted until the month ends" for the current month of a Daily route.
  - **Reminders.** `POST /api/driver/reminders` ignores any period and notifies each parent with a fee that is Overdue, or Due today, for any month. The message is "Reminder: LKR {amount} for {student} on route {route} was due on {d MMM yyyy}." It returns `{ sent }`.
  - **Parent's seats.** `GET /api/parent/applications` gives each Accepted seat `fees`: the unpaid fees (status not `Paid`), oldest first, from the acceptance month to the current month (Monthly) or last month (Daily). It also adds `paymentDay` and `route.pricingType`.
  - **Parent paying.** `POST /api/parent/payments` uses the computed fee as the amount, and gives the same 409 for a Daily route's current month.

- [ ] **Step 1: Extend `smoke.py`:**
  - the driver creates a second route with `pricingType: "Daily"` and `pricePerDay: 500`;
  - the parent's second child gets a seat on it, and the driver accepts it;
  - the trip marks that child `PickedUp` twice today;
  - `GET /driver/payments` for this month shows that item's `fee.days == 1`, `fee.amount == 500` and `fee.status == "Counting"`;
  - `POST /parent/payments` for this month on that seat gives 409;
  - `PUT payment-day 28` returns 28;
  - the monthly seat's fee for this month has `dueOn` equal to the payment day of next month;
  - after the existing cash payment, the payment's `invoiceUrl` is not null.

  Update the existing reminder assertions: `sent` counts only seats with an Overdue fee or one Due today. A freshly accepted seat is neither, so expect `0` where it used to expect `1`.
- [ ] **Step 2: Run the smoke test.** Expected: it fails at `pricingType`.
- [ ] **Step 3: Implement.** Load the month's pickups with one query: `TripEvents` where `Type == PickedUp` and `At` is inside `MonthUtc`, grouped by `ApplicationId` in memory.
- [ ] **Step 4: Run the smoke test and the checks.** Expected: both pass.
- [ ] **Step 5: Commit.** `git commit -m "API: parent fees by payment day, daily or monthly routes, late reminders"`

### Task 4: Admin portal

**Files:**
- Modify: `web-admin/src/types/index.ts`, `src/api/client.ts`, `src/format.ts`, `src/table.ts`, `src/components/ui.tsx`, `src/components/actions.tsx`, `src/components/icons.ts`, `src/components/IncomeChart.tsx`
- Modify: `src/pages/SubscriptionsPage.tsx` (a rewrite), `DashboardPage.tsx`, `DriverDetailPage.tsx`, `PaymentsPage.tsx`, `AccountPage.tsx`, `UsersPage.tsx`, `DriversPage.tsx`
- Test: `web-admin/test/table.test.ts`, and a new `web-admin/test/format.test.ts`

**Interfaces:**
- Consumes: Task 2's and Task 3's JSON shapes.
- Produces:
  - `export const apiOrigin` (the base URL without `/api`) in `client.ts`.
  - `whatsAppLink(digits: string, text?: string): string` in `format.ts`, giving `https://wa.me/<digits>` plus `?text=` encoded when text is given.
  - `lastSixMonths(payments: { paidAt: string | null; amount: number }[], today?: Date)`, returning `{ year, month, paid }[]` with paid totals by the month of `paidAt`. `IncomeChart` draws one series, "Received".
  - `<Phone number whatsApp? />` shows a WhatsApp icon link (new icon `whatsapp`) after the number when `whatsApp` is non-empty.
  - `SubscriptionActions({ row, price, reload })` in `actions.tsx`: approve or reject in a dialog showing the receipt, record cash, remind, WhatsApp, and suspend through the existing `/admin/users/{id}/suspend` with a confirmation. `MarkPaid` is removed.

- [ ] **Step 1: Write the failing tests.**
  - `format.test.ts`: `whatsAppLink("94771234567", "Hi Kamal & co")` == `"https://wa.me/94771234567?text=Hi%20Kamal%20%26%20co"`, and with no text it is `"https://wa.me/94771234567"`.
  - Rewrite the `lastSixMonths` test in `table.test.ts`: payments `{paidAt: "2026-01-10T04:00:00Z", amount: 1500}` twice and `{paidAt: null, amount: 1500}`, with today being 31 Jan 2026, give a last month of `{ year: 2026, month: 1, paid: 3000 }`.
- [ ] **Step 2: Run `cd web-admin && npm test`.** Expected: FAIL, because `whatsAppLink` is missing.
- [ ] **Step 3: Implement the helpers, then the pages, as the spec's portal screens describe.**
  - **Subscriptions page:** tabs filter `drivers` by `waiting` / `NotActive` / `Suspended` / `Active`, and a table of `payments` with an Invoice link `apiOrigin + invoiceUrl` (`target="_blank"`).
  - **My account:** a "GoSchool details" form doing `PUT /admin/settings`, which keeps the current price.
  - **Change price:** a dialog on the Subscriptions page doing the same PUT, which keeps the other two fields.
- [ ] **Step 4: Run `npm test && npm run build && npx oxlint src`.** Expected: all tests pass, the build succeeds, and lint finds 0 errors.
- [ ] **Step 5: Check by eye.** Take headless Chrome screenshots of `/subscriptions`, `/` and `/account` at 1280 and 390 wide. Nothing overlaps.
- [ ] **Step 6: Commit.** `git commit -m "Portal: 30-day subscriptions, receipts, suspend, GoSchool details, WhatsApp, invoices"`

### Task 5: Phone app

**Files:**
- Modify: `mobile/lib/api.dart`, `widgets.dart`, `auth_screens.dart`, `driver_screens.dart`, `parent_screens.dart`, `translations.dart`
- Create: `mobile/lib/subscription_screens.dart` (`SubscriptionSection`, `SubscriptionPayScreen`, `SuspendedScreen`)
- Test: `mobile/test/fake_api.dart`, `mobile/test/screens_test.dart`

**Interfaces:**
- Consumes: Task 2's and Task 3's JSON shapes.
- Produces, helpers:
  - `Api.origin`, a static String: `baseUrl` without a trailing `/api`.
  - In `widgets.dart`:
    - `openLink(BuildContext, Uri)`, which opens outside the app and shows the link as a message when nothing can open it;
    - `openInvoice(BuildContext, String path)`;
    - `WhatsAppButton({required String name, required String number, String? message})`, styled like `CallButton` with `Icons.chat_rounded`, tooltip `tr('WhatsApp {name}')`, and hidden when `number` is empty.
- Produces, screens:
  - `enterApp` routes a Driver with status `Suspended` to `SuspendedScreen()`.
  - `SubscriptionSection()` loads `/driver/subscription` and shows:
    - the status pill: "Paid until {date}", "Overdue {n} days", "Not paid yet", "Suspended" or "Waiting for approval";
    - Pay, which opens `SubscriptionPayScreen(data)`;
    - WhatsApp GoSchool;
    - the payments, each with Invoice.
  - `SubscriptionPayScreen` shows the price, `bankDetails` with Copy, and a receipt photo using `api.upload`, and posts `/driver/subscription/payments`.
  - The driver home `_TodayTab` shows a `Notice` while `me['subscription']['status'] == 'NotActive'`, with a button to `SubscriptionPayScreen`.
  - The route form gets a Monthly / Daily choice sent as `pricingType`.
  - Driver Payments tab cards show:
    - a fee pill for each status;
    - "{days} days × {price}" on Daily routes;
    - "Pay by the {day}th" with Change, a dialog of 1–28 that PUTs `payment-day`;
    - `WhatsAppButton`;
    - Invoice when Completed.
  - The remind button is labelled "Remind parents who are late".
  - Parent Payments tab: "To pay" lists `seat['fees']`, each with Pay opening `PayScreen(seat:, fee:)` (`fee` is required; the month stepper is removed, and the amount and month come from the fee). Past payments have Invoice buttons. A `WhatsAppButton` sits next to every driver `CallButton`.
  - `EditProfileScreen` adds the field `tr('WhatsApp number')` with the hint `tr('Leave empty to use your phone number')`, sent as `whatsAppNumber`.

- [ ] **Step 1: Update `fake_api.dart` and add screens to `screens_test.dart`.**
  - The answers: `'/driver/subscription'` (NotActive, overdue 3 days, one waiting payment, two payments, a bank details string and `whatsApp: '94771234567'`); `fees` on the parent's seats (one Overdue monthly fee, one Due daily fee with `days: 12`); `fee`, `paymentDay` and `pricingType` on the driver payment items; `whatsApp` on every person.
  - The screens: `('suspended', driverAnswers(), const SuspendedScreen(), 0)` and `('subscription-pay', const {}, SubscriptionPayScreen(data: subscriptionAnswer), 0)`. The `pay` entry passes a `fee`.
- [ ] **Step 2: Run `cd mobile && flutter test`.** Expected: a compile failure on `SuspendedScreen`.
- [ ] **Step 3: Implement the screens and add every new string, plus the new notification templates, to `translations.dart`.** Delete the two old subscription templates.
- [ ] **Step 4: Run `flutter analyze && flutter test`.** Expected: "No issues found!" and "All tests passed!". These cover every screen in 3 languages at 3 sizes, with tap targets, labels and contrast checked.
- [ ] **Step 5: Commit.** `git commit -m "App: subscription pay and suspended screens, fee due dates, daily routes, WhatsApp, invoices"`

### Task 6: Whole-system check

- [ ] **Step 1: Check against a fresh database.** Restart the API on a fresh local database, then run `python3 -I backend/smoke.py`, `cd backend && dotnet run checks.cs`, `cd web-admin && npm test && npm run build`, and `cd mobile && flutter analyze && flutter test`. Expected: all pass.
- [ ] **Step 2: Check the migration against the user's existing local database.** It holds older data. Start the API against it and check the log shows the migration applied, then `GET /api/admin/subscriptions` returns 200.
- [ ] **Step 3: Open a demo invoice in Chrome.** Print-preview it to check it fits on one A4 page.
- [ ] **Step 4: Commit any fixes.**
