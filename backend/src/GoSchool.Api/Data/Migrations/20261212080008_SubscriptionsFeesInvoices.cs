using System;
using Microsoft.EntityFrameworkCore.Migrations;
using Npgsql.EntityFrameworkCore.PostgreSQL.Metadata;

#nullable disable

namespace GoSchool.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class SubscriptionsFeesInvoices : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            // Driver subscriptions turn from monthly bills into payments: carry the paid months over before the month columns go.
            migrationBuilder.AddColumn<int>(name: "Method", table: "DriverSubscriptions", type: "integer", nullable: false, defaultValue: 1);
            migrationBuilder.AddColumn<string>(name: "SlipImageUrl", table: "DriverSubscriptions", type: "text", nullable: true);
            migrationBuilder.AddColumn<DateTime>(name: "SubmittedAt", table: "DriverSubscriptions", type: "timestamp with time zone", nullable: false, defaultValueSql: "now()");
            migrationBuilder.AddColumn<DateOnly>(name: "CoversFrom", table: "DriverSubscriptions", type: "date", nullable: true);
            migrationBuilder.AddColumn<DateOnly>(name: "CoversTo", table: "DriverSubscriptions", type: "date", nullable: true);
            migrationBuilder.AddColumn<string>(name: "InvoiceKey", table: "DriverSubscriptions", type: "text", nullable: true);
            migrationBuilder.AddColumn<DateOnly>(name: "PaidUntil", table: "Users", type: "date", nullable: true);
            migrationBuilder.AddColumn<string>(name: "WhatsAppNumber", table: "Users", type: "text", nullable: true);
            migrationBuilder.AddColumn<string>(name: "InvoiceKey", table: "Payments", type: "text", nullable: true);
            migrationBuilder.AddColumn<int>(name: "PricingType", table: "Routes", type: "integer", nullable: false, defaultValue: 0);
            migrationBuilder.AddColumn<int>(name: "PaymentDay", table: "Applications", type: "integer", nullable: false, defaultValue: 1);

            // Status 1 is Completed. Unpaid rows were bills the admin raised, not payments a driver sent, so they go.
            migrationBuilder.Sql("""
                DELETE FROM "DriverSubscriptions" WHERE "Status" <> 1;
                UPDATE "DriverSubscriptions" SET
                    "Method" = 0,
                    "CoversFrom" = make_date("BillingYear", "BillingMonth", 1),
                    "CoversTo" = (make_date("BillingYear", "BillingMonth", 1) + interval '1 month' - interval '1 day')::date,
                    "SubmittedAt" = COALESCE("PaidAt", now()),
                    "InvoiceKey" = replace(gen_random_uuid()::text, '-', '');
                UPDATE "Users" u SET "PaidUntil" = s.until
                    FROM (SELECT "DriverId", max("CoversTo") AS until FROM "DriverSubscriptions" GROUP BY "DriverId") s
                    WHERE s."DriverId" = u."Id";
                UPDATE "Payments" SET "InvoiceKey" = replace(gen_random_uuid()::text, '-', '') WHERE "Status" = 1;
                UPDATE "Applications"
                    SET "PaymentDay" = LEAST(EXTRACT(DAY FROM "RespondedAt" AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Colombo')::int, 28)
                    WHERE "RespondedAt" IS NOT NULL;
                """);

            migrationBuilder.DropIndex(name: "IX_DriverSubscriptions_DriverId_BillingYear_BillingMonth", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "BillingYear", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "BillingMonth", table: "DriverSubscriptions");

            migrationBuilder.CreateTable(
                name: "Settings",
                columns: table => new
                {
                    Id = table.Column<int>(type: "integer", nullable: false)
                        .Annotation("Npgsql:ValueGenerationStrategy", NpgsqlValueGenerationStrategy.IdentityByDefaultColumn),
                    SubscriptionPrice = table.Column<decimal>(type: "numeric(10,2)", nullable: false),
                    WhatsAppNumber = table.Column<string>(type: "text", nullable: true),
                    BankDetails = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Settings", x => x.Id);
                });

            migrationBuilder.InsertData(
                table: "Settings",
                columns: new[] { "Id", "BankDetails", "SubscriptionPrice", "WhatsAppNumber" },
                values: new object[] { 1, null, 1500m, null });

            migrationBuilder.CreateIndex(name: "IX_Payments_InvoiceKey", table: "Payments", column: "InvoiceKey", unique: true);
            migrationBuilder.CreateIndex(name: "IX_DriverSubscriptions_DriverId", table: "DriverSubscriptions", column: "DriverId");
            migrationBuilder.CreateIndex(name: "IX_DriverSubscriptions_InvoiceKey", table: "DriverSubscriptions", column: "InvoiceKey", unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            // Back to one bill per driver and month: the month a payment's cover started, keeping one row per month.
            migrationBuilder.AddColumn<int>(name: "BillingYear", table: "DriverSubscriptions", type: "integer", nullable: false, defaultValue: 0);
            migrationBuilder.AddColumn<int>(name: "BillingMonth", table: "DriverSubscriptions", type: "integer", nullable: false, defaultValue: 0);
            migrationBuilder.Sql("""
                UPDATE "DriverSubscriptions" SET
                    "BillingYear" = EXTRACT(YEAR FROM COALESCE("CoversFrom", "SubmittedAt"::date))::int,
                    "BillingMonth" = EXTRACT(MONTH FROM COALESCE("CoversFrom", "SubmittedAt"::date))::int;
                DELETE FROM "DriverSubscriptions" a USING "DriverSubscriptions" b
                    WHERE a."DriverId" = b."DriverId" AND a."BillingYear" = b."BillingYear" AND a."BillingMonth" = b."BillingMonth" AND a."Id" < b."Id";
                """);

            migrationBuilder.DropTable(name: "Settings");
            migrationBuilder.DropIndex(name: "IX_Payments_InvoiceKey", table: "Payments");
            migrationBuilder.DropIndex(name: "IX_DriverSubscriptions_DriverId", table: "DriverSubscriptions");
            migrationBuilder.DropIndex(name: "IX_DriverSubscriptions_InvoiceKey", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "PaidUntil", table: "Users");
            migrationBuilder.DropColumn(name: "WhatsAppNumber", table: "Users");
            migrationBuilder.DropColumn(name: "PricingType", table: "Routes");
            migrationBuilder.DropColumn(name: "InvoiceKey", table: "Payments");
            migrationBuilder.DropColumn(name: "Method", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "CoversFrom", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "CoversTo", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "InvoiceKey", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "SlipImageUrl", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "SubmittedAt", table: "DriverSubscriptions");
            migrationBuilder.DropColumn(name: "PaymentDay", table: "Applications");

            migrationBuilder.CreateIndex(
                name: "IX_DriverSubscriptions_DriverId_BillingYear_BillingMonth",
                table: "DriverSubscriptions",
                columns: new[] { "DriverId", "BillingYear", "BillingMonth" },
                unique: true);
        }
    }
}
