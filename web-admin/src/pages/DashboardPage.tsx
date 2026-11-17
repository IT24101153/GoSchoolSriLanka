import { Link } from "react-router-dom";
import { useFetch } from "../api/useFetch";
import type { DashboardSummary } from "../types";

function Stat({ label, value, solid }: { label: string; value: string | number; solid?: boolean }) {
  return (
    <div className={solid ? "card solid" : "card"}>
      <small>{label}</small>
      <strong>{value}</strong>
    </div>
  );
}

export function DashboardPage() {
  const { data, error } = useFetch<DashboardSummary>("/admin/dashboard");
  if (error) return <p role="alert">{error}</p>;
  if (!data) return <p>Loading…</p>;

  const s = data.subscriptions;
  return (
    <section>
      <h1>Master Dashboard</h1>
      {data.pendingDrivers > 0 && (
        <p>
          <Link to="/drivers">{data.pendingDrivers} driver(s) waiting for approval →</Link>
        </p>
      )}
      <div className="cards">
        <Stat label="Active drivers" value={data.activeDrivers} />
        <Stat label="Pending driver approvals" value={data.pendingDrivers} />
        <Stat label="Registered parents" value={data.registeredParents} />
        <Stat label="Registered students" value={data.registeredStudents} />
        <Stat label="Total vehicles" value={data.totalVehicles} />
      </div>
      <h2>
        Driver subscriptions — {s.year}-{String(s.month).padStart(2, "0")}
      </h2>
      <div className="cards">
        <Stat label="Revenue this month" value={`LKR ${s.revenue}`} solid />
        <Stat label="Paid" value={s.paid} />
        <Stat label="Pending" value={s.pending} />
        <Stat label="Overdue (all months)" value={s.overdue} />
      </div>
    </section>
  );
}
