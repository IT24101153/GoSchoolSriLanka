# Driver subscription renewals, WhatsApp contact and invoices

Date: 2026-12-12. Status: waiting for the owner's approval.

## Why

GoSchool earns from drivers' monthly subscriptions. The owner wants to collect that fee without cutting drivers off the moment they are late, and to be able to chase, and finally cancel, drivers who keep not paying. Everyone in Sri Lanka already talks on WhatsApp, so drivers, parents and GoSchool should be one tap away from a WhatsApp chat with each other. Every payment, driver to GoSchool and parent to driver, should leave an invoice that people can open and share.

## Goals

1. **One subscription plan.** The admin sets its price in the portal and can change it at any time.
2. **Renewal dates, not calendar months.** Each driver has a "Paid until" date. A driver pays and sends a slip photo, and when the admin approves the payment the date moves forward one month.
3. **Late is visible but not blocking.** An overdue driver sees a notice in the app, and the portal shows them as overdue, but the app keeps working for them. The admin can remind them, WhatsApp them, and finally cancel their membership.
4. **WhatsApp everywhere.** Drivers and parents each have a WhatsApp number they can change at any time. The admin sets GoSchool's own WhatsApp number in the portal. WhatsApp buttons link parent and driver, driver and GoSchool, and the portal and every driver and parent.
5. **Slips are required.** A driver must attach a slip photo to pay GoSchool. Parents already must for bank transfers; cash has no slip.
6. **Invoices are made by the system.** Every approved driver payment and every completed parent payment gets an invoice that the payer, the payee and the admin can open, print or save as a PDF, and share as a link.

## Non-goals

- Online card payments or payment gateways: money still moves by bank transfer or cash.
- Sending WhatsApp messages automatically, through the WhatsApp Business API. The buttons open WhatsApp with the text ready, and the person presses send.
- Automatic reminders on a schedule. The admin reminds by hand.
- More than one plan, discounts or free trials.

## Anti-goals: what would make this a failure even if it works

- A late driver locked out, or their van hidden from parents, before the admin decides to cancel.
- An invoice link that a stranger could guess, since invoices show names, phone numbers and amounts.
- A driver who cannot find out where to send the money.

## Constraints

- Keep the existing stack and layers: ASP.NET Core with EF Core migrations on PostgreSQL, the React admin portal, and the Flutter app. No new libraries.
- Colours and the look stay as they are (see the UI direction note). The new logo is already in place.
- Every new phone-app string goes through `tr()` with Sinhala and Tamil entries in `mobile/lib/translations.dart`. The admin portal is English only.
- Notifications are written in English by the API and translated on the phone by matching them against the templates in `serverMessages` (`mobile/lib/i18n.dart`). Every new or changed notification text needs its template there, and the two old subscription templates go.
- Dates are Colombo dates (`BillingPeriod` already handles the time zone).
- The database migration must carry over the payments already recorded.

## Approaches considered (for invoices)

| | How | Trade-off |
|---|---|---|
| **Chosen: invoice page with a private link** | The API serves one printable HTML page per invoice at `/invoices/{key}`, where the key is a long random token. The apps and the portal open it, and people share the link or use "Save as PDF" from the print dialog. | One design for every screen, no new library, shares naturally on WhatsApp. Needs the unguessable key. |
| PDF files from the server | A PDF library creates a file per invoice. | A real file to attach, but it adds a dependency (the common one, QuestPDF, is paid above a revenue limit) and more code. |
| Invoice screens in each app | Flutter and React each draw the invoice. | Twice the work, nothing shareable outside the apps, and the two designs drift. |

The owner handed the how to Claude; the first was chosen for the reasons above.

## The design

### Rules

- **Price.** A single number in LKR, default 1,500. A new price applies to payments submitted after the change; payments already submitted keep their amount.
- **Paid until.** Stored on the driver as the last day covered, inclusive. Example: a first payment approved on 15 Dec covers 15 Dec to 14 Jan and shows "Paid until 14 Jan". The driver is overdue from 15 Jan.
- **Where a new month starts when a payment is approved:**
  - first payment ever, or first payment after a cancelled membership: on the day of approval;
  - otherwise: the day after the current "Paid until", even if that day is in the past. A driver who is 10 days late pays for those 10 days.
  - A payment made early stacks on the current date: paid until 14 Jan, pays on 2 Jan, gets 14 Feb.
- **A driver's subscription status**, in this order:
  - *Waiting for approval*: a submitted payment has not been decided yet.
  - *Paid*: today is on or before "Paid until".
  - *Overdue*: "Paid until" has passed, shown with the number of days.
  - *Not paid*: no paid month yet; a newly approved driver starts here.
- **Overdue or not paid changes nothing about access.** Only "Cancel membership" does.
- **Statuses apply only to approved drivers.** A driver whose account is still waiting for approval, or was rejected, has no subscription status and cannot pay. (Claude's call.)
- **Cancel membership** suspends the driver, with the existing suspend behaviour: they cannot log in and their routes leave parents' search. It also clears "Paid until". Reactivating, through the existing User access page, brings them back as *Not paid*. As with today's suspend, parents whose children ride with that driver are not told and keep their seats. (Unchanged behaviour, noted so it is a choice.)
- **Reject a slip.** The admin can reject a submitted payment. The driver is notified and can submit again. A rejected payment is deleted, not kept.
- **One payment waiting at a time.** A driver cannot submit a second payment while one is waiting for approval.
- **Cash to GoSchool.** The admin can still record a payment by hand, with no slip. It counts as approved straight away.

### Data

- **New `Settings` table, with a single row:**
  - subscription price;
  - GoSchool WhatsApp number;
  - GoSchool bank details, as free text for drivers ("Bank, branch, account number, name").
- **`User` gains:**
  - `WhatsAppNumber` (optional; when empty, the phone number is used);
  - `PaidUntil` (date, optional, drivers only).
- **`DriverSubscription` becomes one row per driver payment.** It keeps `DriverId`, `Amount`, `Status` (Pending meaning waiting, Completed meaning approved) and `PaidAt` (the approval time). It gains:
  - `SlipImageUrl`;
  - `SubmittedAt`;
  - `CoversFrom` and `CoversTo` (dates, set on approval);
  - `InvoiceKey`.
  - `BillingYear` and `BillingMonth` are removed.
- **`Payment`** (parent to driver) gains `InvoiceKey`, set when it becomes Completed.
- **Migration of existing rows:**
  - Paid subscription rows become approved payments covering their whole calendar month, and each driver's `PaidUntil` becomes the last day of their latest paid month.
  - Unpaid rows are deleted: they were bills the admin created, not payments a driver sent, and in the new model a bill does not exist.
  - Every existing completed row, driver or parent, gets an `InvoiceKey` so old payments have invoices too.
- The demo data is updated to match.

### WhatsApp

- **Number format.** The API turns a stored number into WhatsApp's format in one place: digits only, with a leading `0` replaced by `94` (`0771234567` becomes `94771234567`). It sends that as `whatsApp` next to every `phoneNumber` it already returns: users, the driver on a parent's seat, the parent on a driver's seat or trip rider, and GoSchool's number for drivers.
- **Links.** The buttons open `https://wa.me/<digits>?text=<message>` outside the app (phone) or in a new tab (portal).
- **Phone app:**
  - Edit profile gets a "WhatsApp number" field, with a hint that it is left empty to use the phone number.
  - A green WhatsApp button sits next to every existing Call button: the driver on the parent's screens, and the parent on the driver's seats, requests and trip screens.
  - Drivers also get "WhatsApp GoSchool" in the subscription section, hidden while the admin has not set a number.
- **Portal:**
  - A WhatsApp link next to each phone number shown: users, drivers, the driver detail page, subscriptions and payments.
  - The GoSchool WhatsApp number and bank details are edited on the My account page under "GoSchool details".

### Admin portal

- **Subscriptions page, rebuilt around drivers instead of months.**
  - **Header:** the price ("LKR 1,500 a month") with a "Change price" button that opens a dialog.
  - **Tabs:** Waiting for approval, Overdue, Not paid, Paid, All.
  - **Each row:** the driver, the status with "Paid until" or "Overdue N days", and the actions that fit:
    - **View slip and approve, or reject:** a dialog showing the slip image;
    - **Record cash payment**;
    - **Remind:** an in-app notification such as "Your GoSchool subscription ended on 14 Jan. Please pay LKR 1,500.";
    - **WhatsApp:** the same reminder text, ready to send;
    - **Cancel membership:** with a confirmation that says what it does.
  - **Below the table:** "Payments received", a list of approved payments with an **Invoice** link on each.
  - The "Bill drivers" button and the month stepper go away.
- **Dashboard:**
  - "Waiting for you" lists slips waiting for approval and overdue drivers.
  - The subscription card shows how many drivers are paid up and the money received this month, counting approved payments by approval date.
  - The chart counts by approval month.
- **Driver detail page:** the subscription status, the "Paid until" date and that driver's payments with invoice links.
- **Payments page** (parents to drivers): an **Invoice** link on each completed payment.

### Driver app

- **Profile → GoSchool subscription:**
  - status and "Paid until";
  - a **Pay** button (hidden while a payment is waiting), opening a screen with the price, GoSchool's bank details, a slip photo picker (the same upload the parents' payment screen uses) and **Send**;
  - the list of past payments, each with an **Invoice** button;
  - **WhatsApp GoSchool**.
- **Home:** a notice while overdue or not paid, with a button to the pay screen.
- **Payments tab** (money from parents): an **Invoice** button on each confirmed payment.
- **Notifications:** approved ("Paid until 14 Jan"), rejected, and reminders, all through the existing in-app notifications.

### Parent app

- **Payments tab:** an **Invoice** button on each completed payment.
- **WhatsApp buttons** next to the driver's Call button.
- **Edit profile:** the WhatsApp number field.

### Invoices

- `GET /invoices/{key}` with no login. It returns one HTML page with:
  - the GoSchool logo and an invoice number;
  - the date, who paid and who was paid;
  - what it was for:
    - a subscription with its dates, or
    - the hire fee for a student, route and month;
  - the amount, the method and a "Paid" mark;
  - a "Print or save as PDF" button that is hidden when printing.
- **Invoice numbers:**
  - `GS-<year>-<id>` for driver subscriptions;
  - `HF-<year>-<id>` for hire fees.
- **Who sees the link:** API responses carry `invoiceUrl` (the path) only to people who may see it: the payer, the payee and the admin. The apps put the API host in front.
- **The key:** 128 random bits, URL-safe. An unknown key returns 404.

## Left to the builder

Endpoint names and shapes; how the portal and app screens are split into components; translation wording; the exact invoice layout, as long as it carries the fields above and prints on one A4 page; and tests at the level the project already has (API smoke script, web unit tests, Flutter widget tests with the fake API).
