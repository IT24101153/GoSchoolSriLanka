import { money, monthName } from "../format";
import { lastSixMonths, roundUp } from "../table";
import type { Subscription } from "../types";
import { Empty } from "./ui";

const axis = new Intl.NumberFormat("en-GB", { notation: "compact" });
const shortMonth = new Intl.DateTimeFormat("en", { month: "short" });

/** One column a month: what drivers paid, and on top of it what they still owe. */
export function IncomeChart({ subscriptions }: { subscriptions: Subscription[] }) {
  const months = lastSixMonths(subscriptions);
  const highest = Math.max(...months.map((m) => m.paid + m.unpaid));
  if (highest === 0) return <Empty icon="bill">No driver has been billed in the last six months.</Empty>;

  const top = roundUp(highest);
  const number = top < 10_000 ? (n: number) => n.toLocaleString("en-GB") : (n: number) => axis.format(n);
  const height = (amount: number) => ({ height: `${(amount / top) * 100}%` });

  return (
    <div className="chart">
      <p className="legend">
        <i className="paid" /> Paid <i className="unpaid" /> Not paid
      </p>
      <div className="axis" aria-hidden="true">
        {[top, top / 2, 0].map((n) => (
          <span key={n}>{number(n)}</span>
        ))}
      </div>
      <div className="plot">
        {months.map(({ year, month, paid, unpaid }) => (
          <div
            key={month}
            className="column"
            tabIndex={0}
            role="img"
            aria-label={`${monthName(year, month)}: ${money(paid)} paid, ${money(unpaid)} not paid`}
          >
            {unpaid > 0 && <i className="unpaid" style={height(unpaid)} />}
            {paid > 0 && <i className="paid" style={height(paid)} />}
            <span className="month">{shortMonth.format(new Date(year, month - 1))}</span>
            <span className="tip">
              <b>{monthName(year, month)}</b>
              <span>
                <strong>{money(paid)}</strong> paid
              </span>
              <span>
                <strong>{money(unpaid)}</strong> not paid
              </span>
            </span>
          </div>
        ))}
      </div>
    </div>
  );
}
