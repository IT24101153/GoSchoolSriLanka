import { useState } from "react";
import { Link } from "react-router-dom";
import { useFetch } from "../api/useFetch";
import { AccountActions, MarkPaid } from "../components/actions";
import { IncomeChart } from "../components/IncomeChart";
import { Empty, Loading, Meter, Page, Person, Problem, Stat } from "../components/ui";
import { day, money, monthName, plural } from "../format";
import type { DashboardSummary, DriverRow, SubscriptionRow } from "../types";

const today = new Intl.DateTimeFormat("en-GB", { weekday: "long", day: "numeric", month: "long", year: "numeric" });

export default function DashboardPage() {
  const [now] = useState(() => new Date());
  const summary = useFetch<DashboardSummary>("/admin/dashboard");
  const pending = useFetch<DriverRow[]>("/admin/drivers?status=Pending");
  const bills = useFetch<SubscriptionRow[]>("/admin/subscriptions");
  const failed = [summary, pending, bills].filter((request) => request.error);
  const s = summary.data;
  const overdue = bills.data?.filter((b) => b.subscription.status === "Overdue") ?? [];

  return (
    <Page title="Dashboard" lead={today.format(now)}>
      <Problem error={failed[0]?.error ?? null} retry={() => failed.forEach((request) => request.reload())} />
      <div className="dashboard">
        <section className="card" aria-labelledby="waiting">
          <h2 id="waiting">Waiting for you</h2>
          {!pending.data || !bills.data ? (
            <Loading />
          ) : pending.data.length + overdue.length === 0 ? (
            <Empty icon="done">Nothing right now. New drivers and late subscriptions show up here.</Empty>
          ) : (
            <ul className="list">
              {pending.data.map((d) => (
                <li key={`driver ${d.id}`}>
                  <Person
                    name={d.fullName}
                    to={`/drivers/${d.id}`}
                    detail={d.vehicle ? `${d.vehicle.registrationNumber}, ${plural(d.vehicle.capacity, "seat")}. Joined ${day(d.createdAt)}` : `Joined ${day(d.createdAt)}`}
                  />
                  <div className="buttons">
                    <AccountActions user={d} />
                  </div>
                </li>
              ))}
              {overdue.map(({ subscription, driver }) => (
                <li key={`bill ${subscription.id}`}>
                  <Person
                    name={driver.fullName}
                    to={`/drivers/${driver.id}`}
                    detail={`Owes ${money(subscription.amount)} for ${monthName(subscription.billingYear, subscription.billingMonth)}`}
                  />
                  <div className="buttons">
                    <MarkPaid subscription={subscription} driver={driver.fullName} />
                  </div>
                </li>
              ))}
            </ul>
          )}
        </section>

        <section className="card month" aria-labelledby="month">
          <h2 id="month">{s ? `${monthName(s.subscriptions.year, s.subscriptions.month)} subscriptions` : "Subscriptions"}</h2>
          {!s ? (
            <Loading />
          ) : (
            <>
              <p className="hero">{money(s.subscriptions.revenue)}</p>
              <p className="muted">collected from drivers so far</p>
              {s.subscriptions.paid + s.subscriptions.pending > 0 ? (
                <>
                  <Meter value={s.subscriptions.paid} max={s.subscriptions.paid + s.subscriptions.pending} label="Drivers who have paid" />
                  <p>
                    {s.subscriptions.paid} of {plural(s.subscriptions.paid + s.subscriptions.pending, "driver")} paid
                  </p>
                </>
              ) : (
                <p>No driver has been billed this month yet.</p>
              )}
              <Link className="button quiet" to="/subscriptions">
                See subscriptions
              </Link>
            </>
          )}
        </section>

        <div className="stats">
          <Stat icon="driver" value={s?.activeDrivers ?? "–"} label="Active drivers" to="/drivers?status=Active" />
          <Stat icon="van" value={s?.totalVehicles ?? "–"} label="Vehicles" to="/vehicles" />
          <Stat icon="family" value={s?.registeredParents ?? "–"} label="Parents" to="/users?role=Parent" />
          <Stat icon="student" value={s?.registeredStudents ?? "–"} label="Students" to="/students" />
        </div>

        <section className="card wide" aria-labelledby="income">
          <h2 id="income">Driver subscriptions by month, LKR</h2>
          {bills.data ? <IncomeChart subscriptions={bills.data.map((b) => b.subscription)} /> : <Loading />}
        </section>
      </div>
    </Page>
  );
}
