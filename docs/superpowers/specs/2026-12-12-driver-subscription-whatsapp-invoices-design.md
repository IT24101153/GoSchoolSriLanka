# Subscriptions, parent fees, WhatsApp contact and invoices

Date: 2026-12-12. Status: approved by the owner on 2026-12-12 (second version: 30-day periods, suspended drivers see a pay screen, parent fees by payment date and daily or monthly pricing).

## Why

- **Subscriptions:** GoSchool earns from drivers' subscriptions. The owner wants to collect that fee without cutting drivers off the moment they are late. Drivers who keep not paying should be suspendable until they pay.
- **Parent fees:** drivers earn from parents. A driver should be able to set when each child's fee is due, charge by the month or by the days the child actually rode, and chase late parents.
- **WhatsApp:** everyone already talks on WhatsApp, so drivers, parents and GoSchool should be one tap from a WhatsApp chat with each other.
- **Invoices:** every payment should leave an invoice that people can open and share.

## Goals

1. **One subscription plan.** The admin sets the price in the portal and can change it at any time. A change applies to every driver from their next payment.
2. **30 days per payment.** A driver pays GoSchool's bank account, uploads the receipt, and the admin approves it. That covers 30 days. A driver can also reach the admin on WhatsApp.
3. **Three driver statuses:**
   - **Active:** paid.
   - **Not active:** not paid. The app still works.
   - **Suspended:** set by the admin. The app shows only a "please pay" screen with GoSchool's bank details, the receipt upload and WhatsApp. When the admin approves the payment the driver is Active again.
4. **Parent fees:**
   - A driver chooses for each route whether it is priced monthly (the monthly price) or daily (the price per day × the days the van picked the child up).
   - Each child has a payment date, which the driver can change.
   - Parents and drivers see what is due, when, and whether it is late, and the driver can remind late parents.
5. **WhatsApp everywhere.** Drivers and parents keep a WhatsApp number they can change. The admin sets GoSchool's WhatsApp number. WhatsApp buttons link:
   - parent and driver;
   - driver and GoSchool;
   - the portal and every driver and parent.
6. **Receipts are required** for a driver paying GoSchool and for a parent paying by bank transfer. Cash has none.
7. **Invoices are made by the system** for every approved driver payment and every completed parent payment. The payer, the payee and the admin can open, print or save each invoice as a PDF, and share its link.

## Non-goals

- Card payments or payment gateways.
- Sending WhatsApp messages automatically; the buttons open WhatsApp with the text ready, and the person presses send.
- Scheduled automatic reminders.
- More than one subscription plan, discounts, or free trials.
- Parents paying a month in advance on a daily route.
- Splitting a monthly fee when a child starts partway through a month (prorating).

## Anti-goals

- A driver locked out without the admin deciding it.
- An invoice link a stranger could guess.
- A driver or parent who cannot see where to send the money.
- A suspended driver who cannot find out why the app stopped working or how to fix it.

## Constraints

- **Stack:** keep the existing stack and layers (ASP.NET Core 10 and EF Core migrations on PostgreSQL, the React admin portal, the Flutter app). No new libraries.
- **Look:** keep the look and colours.
- **Phone-app text:** every new phone-app string goes through `tr()` with Sinhala and Tamil entries in `mobile/lib/translations.dart`.
- **Notifications:** the API writes notifications in English, and the phone translates them by matching the templates in `serverMessages`. Every new or changed notification text needs its template there, and templates for texts the API no longer sends go.
- **Portal language:** the admin portal is English only.
- **Dates:** dates are Colombo dates.
- **Existing data:** the migration must carry over recorded payments.

## Approaches considered (for invoices)

| | How | Trade-off |
|---|---|---|
| **Chosen: invoice page with a private link** | The API serves one printable HTML page per invoice at `/invoices/{key}`, where the key is a long random token. | One design for every screen, no new library, shares naturally on WhatsApp. Needs an unguessable key. |
| PDF files from the server | A PDF library makes a file per invoice. | A real file, but a new dependency (QuestPDF is paid above a revenue limit) and more code. |
| Invoice screens in each app | Flutter and React each draw it. | Twice the work, nothing shareable, and the designs drift. |

## Driver subscription

### Rules

- **Price.** A single LKR amount, default 1,500, held in settings. A payment's amount is the price when it is submitted.
- **One payment covers 30 days, inclusive.** Example: covering from 15 Dec means paid until 13 Jan.
- **Where the 30 days start when a payment is approved:**
  - on the approval day, for a first payment ever or for a driver who is suspended at that moment, since they could not use the app;
  - otherwise the day after the current "paid until", even when that day has passed (a late driver pays for the days they used), and early payments stack.
- **Statuses**, for drivers whose account was approved:
  - **Active** when today is on or before "paid until".
  - **Not active** otherwise, shown as "Not paid yet" or "Overdue N days".
  - **Suspended** when the admin suspended the account.
  - Separately, a payment can be *waiting for approval*.
- **Driver accounts still waiting for approval, or rejected,** have no subscription status and cannot pay.
- **Suspended drivers** can log in, but every API call except these answers 403 with `code: "suspended"` and a message:
  - their own account calls (`/api/auth/*`);
  - uploads;
  - notifications;
  - their subscription and paying it.
- **Approving the payment of a suspended driver makes them Active.**
- **Suspended parents** are unchanged: they cannot log in.
- **Parents of a suspended driver's riders** are not told and keep their seats (today's behaviour). The driver's routes leave parents' search, as today.
- **One payment waiting at a time.** The admin can reject it (it is deleted and the driver is told) or approve it.
- **Cash.** The admin can also record a cash payment with no receipt, which counts as approved at once.

### Screens

- **Portal, Subscriptions page:**
  - The price with "Change price".
  - Tabs: Waiting for approval, Not active, Suspended, Active, All.
  - One row per approved driver, with the status, "paid until" or the days overdue, and these actions:
    - see the receipt, then approve or reject;
    - record cash;
    - remind (an in-app notification);
    - WhatsApp (the reminder text ready to send);
    - suspend (with a confirmation).
  - Below the table, the payments received, each with an invoice link.
- **Portal, Dashboard:**
  - "Waiting for you" lists receipts to approve and drivers who are not active.
  - The subscription card shows how many drivers are paid up and the money approved this month.
  - The chart totals approved payments by month of approval.
- **Portal, driver detail page:** the status, "paid until" and that driver's payments with invoice links.
- **Portal, My account:** "GoSchool details", with GoSchool's WhatsApp number and the bank details drivers pay into.
- **App, driver profile "GoSchool subscription":**
  - the status;
  - "Pay", opening a screen with the price, GoSchool's bank details, a receipt photo and Send;
  - "WhatsApp GoSchool";
  - the past payments with Invoice buttons.
- **App, driver home:** a notice while not active, linking to the pay screen.
- **App, suspended driver:** the only screen is "Your membership is suspended", with the same pay content and a log-out button.

## Parent fees

### Rules

- **Pricing type.** Each route is either **Monthly** (the default, which existing routes become) or **Daily**. The driver picks it in the route form.
- **Payment day.** Each accepted seat has a payment day from 1 to 28. On acceptance it is set to that day of the month, with 29, 30 and 31 becoming 28. The driver can change it. Existing accepted seats get the day they were accepted.
- **Fees are kept per calendar month**, as today.
  - The fee for month M is due on the payment day of the month after M. Example: payment day 5, so December's fee is due 5 January.
  - **Monthly routes:** the fee is the monthly price.
  - **Daily routes:** the fee is the price per day × the number of Colombo dates in M on which the van marked the child "Picked up". (Claude's call: one due rule for both kinds, because a daily fee is only known once its month has ended.)
- **Which months a seat owes:** from the month it was accepted, up to and including the current month for monthly routes, and up to last month for daily routes (the current month is "still counting" and cannot be paid yet).
- **The status of a month's fee:**
  - **Paid**;
  - **Waiting** (the parent paid and the driver has not confirmed);
  - **Counting** (a daily route's current month);
  - **Due** (with its due date);
  - **Overdue** (with the number of days since the due date).
- **Reminders.** The driver's "Remind parents who are late" notifies parents with an Overdue fee, or one due today, on any month. Each parent also has a WhatsApp button.
- **Recording cash, or a parent paying,** uses the computed fee as the amount.

### Screens

- **App, driver Payments tab** (month by month, as today). Each child shows:
  - the fee, with "12 days × LKR 800" on daily routes;
  - its status and due date;
  - the payment day, with "Change";
  - Call and WhatsApp;
  - an Invoice button once paid.
- **App, route form:** "How do parents pay?" with Monthly or Daily.
- **App, parent Payments tab:** "To pay" lists each unpaid fee with its month, amount, due date and status. "Pay" opens the existing pay screen for that month, without a month picker. Past payments have Invoice buttons.
- **Portal, Payments page:** an Invoice link on each completed payment.

## WhatsApp

- **The number.** A user's WhatsApp number is their own if set, otherwise their phone number. The API sends it ready for WhatsApp as `whatsApp`: digits only, with a leading `0` replaced by `94` and 9 digits starting with `7` getting `94` in front. So `0771234567` becomes `94771234567`. It goes next to every `phoneNumber` the API returns, and as GoSchool's number to drivers.
- **The buttons** open `https://wa.me/<digits>?text=<message>`: outside the app on phones, in a new tab in the portal.
- **Editing.** Edit profile in the app gets "WhatsApp number", with a hint to leave it empty to use the phone number. The portal shows a WhatsApp link next to each phone number.

## Invoices

- **The page.** `GET /invoices/{key}` with no login. It returns one HTML page that prints on one A4 page, with:
  - the GoSchool logo and the invoice number:
    - `GS-<year>-<id>` for subscriptions;
    - `HF-<year>-<id>` for hire fees;
  - the date paid, and who paid whom;
  - what it was for:
    - a subscription with its dates, or
    - a hire fee with the student, route and month, and the days × price on daily routes;
  - the amount, the method and a "Paid" mark;
  - a "Print or save as PDF" button that is hidden when printed.
- **Access.** Responses carry `invoiceUrl` (the path) only to the payer, the payee and the admin. The apps put the API's host in front.
- **The key.** 128 random bits, URL-safe. An unknown key gives 404.

## Data

- **New `Settings` table,** with one row: `SubscriptionPrice`, `WhatsAppNumber`, `BankDetails`.
- **`User` gains** `WhatsAppNumber` and `PaidUntil` (a date).
- **`DriverSubscription` becomes one row per driver payment.** It gains `Method`, `SlipImageUrl`, `SubmittedAt`, `CoversFrom`, `CoversTo` and `InvoiceKey`, and loses `BillingYear` and `BillingMonth`.
- **`Payment` gains** `InvoiceKey`.
- **`DriverRoute` gains** `PricingType`.
- **`Application` gains** `PaymentDay`.
- **Migration of existing rows:**
  - Paid subscription rows become approved payments covering their calendar month, and each driver's `PaidUntil` becomes the end of their latest one.
  - Unpaid subscription rows, which were bills and not payments, are deleted.
  - Completed rows of both kinds get invoice keys.
  - The demo data is updated to match.

## Left to the builder

Endpoint names and shapes; component splits; translation wording; the exact invoice layout; and tests at the project's level:

- the API smoke script;
- a one-file C# check for the date rules;
- web unit tests;
- Flutter screen tests with the fake API.
