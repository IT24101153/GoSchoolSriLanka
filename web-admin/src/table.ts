
/** Every value in a row, however deep, under a key such as "driver.fullName". */
function flatten(value: unknown, key = "", out: Record<string, string> = {}) {
  if (value !== null && typeof value === "object") {
    for (const [name, child] of Object.entries(value)) flatten(child, key ? `${key}.${name}` : name, out);
  } else {
    out[key] = value == null ? "" : String(value);
  }
  return out;
}

/** All of a row's values as one lower-case text to search in. */
export const searchText = (row: unknown) => Object.values(flatten(row)).join("\n").toLowerCase();

function csvCell(text: string) {
  // Names and comments are typed by users; a leading = + - @ would run as a formula when the file is opened in Excel.
  const safe = /^[=+\-@]/.test(text) ? `'${text}` : text;
  return `"${safe.replaceAll('"', '""')}"`;
}

export function toCsv(rows: unknown[]) {
  const flat = rows.map((row) => flatten(row));
  const columns = [...new Set(flat.flatMap((row) => Object.keys(row)))];
  const lines = [columns, ...flat.map((row) => columns.map((column) => row[column] ?? ""))];
  return lines.map((cells) => cells.map(csvCell).join(",")).join("\n");
}

const collator = new Intl.Collator("en", { numeric: true, sensitivity: "base" });

export function compare(a: string | number, b: string | number) {
  return typeof a === "number" && typeof b === "number" ? a - b : collator.compare(String(a), String(b));
}

/** What drivers were billed in each of the last six months, split into what they paid and what they have not. */
/** What drivers paid in each of the last six months, counted in the month each payment was approved. */
export function lastSixMonths(payments: { paidAt: string | null; amount: number }[], today = new Date()) {
  return [5, 4, 3, 2, 1, 0].map((ago) => {
    const date = new Date(today.getFullYear(), today.getMonth() - ago);
    const total = { year: date.getFullYear(), month: date.getMonth() + 1, paid: 0 };
    for (const p of payments) {
      if (!p.paidAt) continue;
      const paid = new Date(p.paidAt);
      if (paid.getFullYear() === total.year && paid.getMonth() + 1 === total.month) total.paid += p.amount;
    }
    return total;
  });
}

/** The first of 1, 2, 5, 10, 20, 50, 100… that is not below the value: a clean top for a chart's axis. */
export function roundUp(value: number) {
  const unit = 10 ** Math.floor(Math.log10(value));
  return unit * [1, 2, 5, 10].find((n) => n * unit >= value)!;
}
