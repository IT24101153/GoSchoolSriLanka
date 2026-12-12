using GoSchool.Api.Models;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace GoSchool.Api.Data;

/// Development-only sample accounts and activity, so every screen has something to show.
/// Passwords are public in this file: never call this outside Development.
public static class DemoData
{
    public const string Password = "Demo123!";

    public static async Task SeedAsync(GoSchoolDbContext db, IPasswordHasher<User> hasher)
    {
        async Task<User> Account(User template)
        {
            var user = await db.Users.Include(u => u.Vehicle).FirstOrDefaultAsync(u => u.Email == template.Email);
            if (user is not null) return user;
            template.PasswordHash = hasher.HashPassword(template, Password);
            db.Users.Add(template);
            return template;
        }

        var driver = await Account(new User
        {
            Role = UserRole.Driver, FullName = "Demo Driver", Email = "driver@goschool.lk", PhoneNumber = "0772222222",
            Vehicle = new Vehicle { RegistrationNumber = "WP-1234", Capacity = 12 },
        });
        // Parents only see drivers whose vehicle is approved and who have bank details to pay into.
        driver.Vehicle!.ApprovalStatus = AccountStatus.Active;
        driver.BankName ??= "Bank of Ceylon";
        driver.BankBranch ??= "Nugegoda";
        driver.BankAccountNumber ??= "8001234567";

        var parent = await Account(new User
        {
            Role = UserRole.Parent, FullName = "Demo Parent", Email = "parent@goschool.lk", PhoneNumber = "0771111111",
            HomeAddress = "Colombo", HomeLatitude = 6.9271, HomeLongitude = 79.8612,
        });
        var parent2 = await Account(new User
        {
            Role = UserRole.Parent, FullName = "Second Parent", Email = "parent2@goschool.lk", PhoneNumber = "0773333333",
            HomeAddress = "Nugegoda", HomeLatitude = 6.8649, HomeLongitude = 79.8997,
        });
        // Waiting in the admin approval queue; on mobile this account shows the "under review" screen.
        await Account(new User
        {
            Role = UserRole.Driver, Status = AccountStatus.Pending, FullName = "Pending Driver", Email = "pending@goschool.lk", PhoneNumber = "0774444444",
            Vehicle = new Vehicle { RegistrationNumber = "WP-5678", Capacity = 8 },
        });
        if (!await db.Reviews.AnyAsync(r => r.Driver.Email == driver.Email))
            db.Reviews.Add(new Review { Driver = driver, Parent = parent, Rating = 5, Comment = "Always on time and careful with the children." });
        await db.SaveChangesAsync();

        // Everything below is created once; after that the data is yours to change.
        if (await db.Routes.AnyAsync(r => r.DriverId == driver.Id)) return;

        RouteStop Stop(int sequence, string school, string pickup, double lat, double lon, int hour, int minute) => new()
        {
            Sequence = sequence, School = school, PickupAddress = pickup, Latitude = lat, Longitude = lon, ArrivalTime = new TimeOnly(hour, minute),
        };
        var royal = Stop(1, "Royal College", "Reid Avenue, Colombo 07", 6.9049, 79.8612, 7, 0);
        var visakha = Stop(2, "Visakha Vidyalaya", "Vajira Road, Colombo 04", 6.8935, 79.8553, 7, 20);
        var colombo = new DriverRoute { Driver = driver, Name = "Colombo 07 Morning", PricePerDay = 800, PricePerMonth = 15000, Stops = { royal, visakha } };
        var nugegoda = new DriverRoute
        {
            Driver = driver, Name = "Nugegoda to Colombo", PricePerDay = 700, PricePerMonth = 13000,
            Stops =
            {
                Stop(1, "Anula Vidyalaya", "High Level Road, Nugegoda", 6.8721, 79.8890, 6, 45),
                Stop(2, "Ananda College", "Maradana Road, Colombo 10", 6.9240, 79.8676, 7, 15),
            },
        };
        db.Routes.AddRange(colombo, nugegoda);

        Student Child(User owner, string name, RouteStop school) => new()
        {
            Parent = owner, Name = name, School = school.School, SchoolAddress = school.PickupAddress,
            SchoolLatitude = school.Latitude, SchoolLongitude = school.Longitude,
            PrimaryContactNumber = owner.PhoneNumber, EmergencyContactNumber = "0112345678",
        };
        var nethmi = Child(parent, "Nethmi Perera", visakha);
        var kavindu = Child(parent, "Kavindu Perera", royal);
        var sahan = Child(parent2, "Sahan Silva", royal);
        db.Students.AddRange(nethmi, kavindu, sahan);

        var (year, month) = BillingPeriod.Current();
        var (lastYear, lastMonth) = month == 1 ? (year - 1, 12) : (year, month - 1);
        Payment Paid(int y, int m, PaymentMethod method, PaymentStatus status) => new()
        {
            BillingYear = y, BillingMonth = m, Amount = colombo.PricePerMonth, Method = method, Status = status,
            PaidAt = status == PaymentStatus.Completed ? DateTime.UtcNow : null,
            InvoiceKey = status == PaymentStatus.Completed ? Billing.InvoiceKey() : null,
        };
        Application Seat(Student student, RouteStop stop, ApplicationStatus status, params Payment[] payments) => new()
        {
            Student = student, Route = colombo, Stop = stop, Status = status,
            RespondedAt = status == ApplicationStatus.Pending ? null : DateTime.UtcNow, Payments = payments,
            PaymentDay = Billing.PaymentDay(DateTime.UtcNow),
        };
        db.Applications.AddRange(
            // Paid up: last month and this month in cash.
            Seat(nethmi, visakha, ApplicationStatus.Accepted,
                Paid(lastYear, lastMonth, PaymentMethod.Cash, PaymentStatus.Completed), Paid(year, month, PaymentMethod.Cash, PaymentStatus.Completed)),
            // Bank transfer submitted, waiting for the driver to confirm.
            Seat(kavindu, royal, ApplicationStatus.Accepted, Paid(year, month, PaymentMethod.Bank, PaymentStatus.Pending)),
            // New request for the driver to accept or decline.
            Seat(sahan, royal, ApplicationStatus.Pending));

        // Paid for the 30 days that ended 3 days ago, so the demo driver shows as not active, with a new receipt waiting.
        var today = Billing.Today();
        driver.PaidUntil = today.AddDays(-3);
        db.DriverSubscriptions.AddRange(
            new DriverSubscription
            {
                Driver = driver, Amount = 1500, Method = PaymentMethod.Cash, Status = PaymentStatus.Completed,
                SubmittedAt = DateTime.UtcNow.AddDays(-33), PaidAt = DateTime.UtcNow.AddDays(-33),
                CoversFrom = today.AddDays(-32), CoversTo = today.AddDays(-3), InvoiceKey = Billing.InvoiceKey(),
            },
            new DriverSubscription { Driver = driver, Amount = 1500, SlipImageUrl = "https://res.cloudinary.com/demo/image/upload/sample.jpg" });

        db.Notifications.AddRange(
            new Notification { User = driver, Message = "Sahan Silva applied for a seat on Colombo 07 Morning." },
            new Notification { User = driver, Message = "Kavindu Perera's bank transfer is waiting for your confirmation." },
            new Notification { User = driver, Message = "Your GoSchool account was approved.", IsRead = true },
            new Notification { User = parent, Message = "Demo Driver accepted Nethmi Perera's seat request." },
            new Notification { User = parent, Message = "Demo Driver accepted Kavindu Perera's seat request.", IsRead = true });

        await db.SaveChangesAsync();
    }
}
