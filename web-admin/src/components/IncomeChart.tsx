import { money, monthName } from "../format";
import { lastSixMonths, roundUp } from "../table";
import { Empty } from "./ui";

const axis = new Intl.NumberFormat("en-GB", { notation: "compact" });
const shortMonth = new Intl.DateTimeFormat("en", { month: "short" });

/** One column a month: what drivers paid GoSchool, by the month it was approved. */
export function IncomeChart({ payments }: { payments: { paidAt: string | null; amount: number }[] }) {
  const months = lastSixMonths(payments);
  const highest = Math.max(...months.map((m) => m.paid));
  if (highest === 0) return <Empty icon="bill">No driver payment was approved in the last six months.</Empty>;

  const top = roundUp(highest);
  const number = top < 10_000 ? (n: number) => n.toLocaleString("en-GB") : (n: number) => axis.format(n);

  return (
    <div className="chart">
      <p className="legend">
        <i className="paid" /> Received
      </p>
      <div className="axis" aria-hidden="true">
        {[top, top / 2, 0].map((n) => (
          <span key={n}>{number(n)}</span>
        ))}
      </div>
      <div className="plot">
        {months.map(({ year, month, paid }) => (
          <div key={month} className="column" tabIndex={0} role="img" aria-label={`${monthName(year, month)}: ${money(paid)} received`}>
            {paid > 0 && <i className="paid" style={{ height: `${(paid / top) * 100}%` }} />}
            <span className="month">{shortMonth.format(new Date(year, month - 1))}</span>
            <span className="tip">
              <b>{monthName(year, month)}</b>
              <span>
                <strong>{money(paid)}</strong> received
              </span>
            </span>
          </div>
        ))}
      </div>
    </div>
  );
}
