import assert from "node:assert/strict";
import test from "node:test";
import { compare, lastSixMonths, roundUp, searchText, toCsv } from "../src/table.ts";
import type { Subscription } from "../src/types/index.ts";

test("the CSV never lets a typed name run as an Excel formula", () => {
  const csv = toCsv([{ name: '=HYPERLINK("http://x")', driver: { phone: "+94 77" } }, { name: "Nimal", extra: null }]);
  assert.equal(csv, '"name","driver.phone","extra"\n"\'=HYPERLINK(""http://x"")","\'+94 77",""\n"Nimal","",""');
});

test("search looks at values, however deep, and not at field names", () => {
  const text = searchText({ id: 7, driver: { fullName: "Kamal Perera" }, vehicle: null });
  assert.ok(text.includes("kamal"));
  assert.ok(!text.includes("fullname"));
});

test("numbers sort as numbers, and numbers inside text too", () => {
  assert.deepEqual([10, 9, 100].sort(compare), [9, 10, 100]);
  assert.deepEqual(["WP-10", "wp-9", "CP-1"].sort(compare), ["CP-1", "wp-9", "WP-10"]);
});

test("six months of billing, across a new year", () => {
  const bill = (billingYear: number, billingMonth: number, status: Subscription["status"]) =>
    ({ billingYear, billingMonth, status, amount: 1500 }) as Subscription;
  const months = lastSixMonths(
    [bill(2026, 1, "Completed"), bill(2026, 1, "Pending"), bill(2025, 12, "Overdue"), bill(2025, 1, "Completed")],
    new Date(2026, 0, 31),
  );
  assert.deepEqual(months.map((m) => `${m.year}-${m.month}`), ["2025-8", "2025-9", "2025-10", "2025-11", "2025-12", "2026-1"]);
  assert.deepEqual(months.map((m) => [m.paid, m.unpaid]), [[0, 0], [0, 0], [0, 0], [0, 0], [0, 1500], [1500, 1500]]);
});

test("the chart's axis ends on a round number", () => {
  assert.deepEqual([1, 1500, 2000, 4999, 5001, 120000].map(roundUp), [1, 2000, 2000, 5000, 10000, 200000]);
});
