import { useState } from "react";
import { Link } from "react-router-dom";
import { useFetch } from "../api/useFetch";
import { AccountActions, SubscriptionActions } from "../components/actions";
import { IncomeChart } from "../components/IncomeChart";
import { Empty, Loading, Meter, PaidUntil, Page, Person, Problem, Stat } from "../components/ui";
import { day, money, plural } from "../format";
import type { DashboardSummary, DriverRow, Subscriptions } from "../types";

const today = new Intl.DateTimeFormat("en-GB", { weekday: "long", day: "numeric", month: "long", year: "numeric" });

export default function DashboardPage() {
  const [now] = useState(() => new Date());
  const summary = useFetch<DashboardSummary>("/admin/dashboard");
  const pending = useFetch<DriverRow[]>("/admin/drivers?status=Pending");
  const bills = useFetch<Subscriptions>("/admin/subscriptions");
  const failed = [summary, pending, bills].filter((request) => request.error);
  const s = summary.data;
  // receipts to check first, then drivers who have not paid
  const late = bills.data?.drivers.filter((d) => d.waiting || d.state.status === "NotActive").sort((a, b) => Number(!a.waiting) - Number(!b.waiting)) ?? [];
  const members = s ? s.subscriptions.active + s.subscriptions.notActive + s.subscriptions.suspended : 0;

  return (
    <Page title="Dashboard" lead={today.format(now)}>
      <Problem error={failed[0]?.error ?? null} retry={() => failed.forEach((request) => request.reload())} />
      <div className="dashboard">
        <section className="card" aria-labelledby="waiting">
          <h2 id="waiting">Waiting for you</h2>
          {!pending.data || !bills.data ? (
            <Loading />
          ) : pending.data.length + late.length === 0 ? (
            <Empty icon="done">Nothing right now. New drivers, receipts and late subscriptions show up here.</Empty>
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
              {late.map((row) => (
                <li key={`member ${row.driver.id}`}>
                  <Person
                    name={row.driver.fullName}
                    to={`/drivers/${row.driver.id}`}
                    detail={row.waiting ? `Sent a receipt for ${money(row.waiting.amount)}` : <PaidUntil state={row.state} />}
                  />
                  <div className="buttons">
                    <SubscriptionActions row={row} price={bills.data!.price} />
                  </div>
                </li>
              ))}
            </ul>
          )}
        </section>

        <section className="card month" aria-labelledby="month">
          <h2 id="month">Subscriptions</h2>
          {!s ? (
            <Loading />
          ) : (
            <>
              <p className="hero">{money(s.subscriptions.revenue)}</p>
              <p className="muted">approved from drivers this month</p>
              {members > 0 ? (
                <>
                  <Meter value={s.subscriptions.active} max={members} label="Drivers who are paid up" />
                  <p>
                    {s.subscriptions.active} of {plural(members, "driver")} paid up
                  </p>
                </>
              ) : (
                <p>No driver is approved yet.</p>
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
          {bills.data ? <IncomeChart payments={bills.data.payments.map((p) => p.payment)} /> : <Loading />}
        </section>
      </div>
    </Page>
  );
}
