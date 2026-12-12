import { useMemo } from "react";
import { useFetch } from "../api/useFetch";
import { AccountActions } from "../components/actions";
import { DataTable, type Column } from "../components/DataTable";
import { Badge, Page, Person, Phone, Plate, Problem, Tabs } from "../components/ui";
import { day, plural } from "../format";
import { useParam } from "../hooks";
import type { DriverRow } from "../types";

const columns: Column<DriverRow>[] = [
  { title: "Driver", cell: (d) => <Person name={d.fullName} detail={<Phone number={d.phoneNumber} whatsApp={d.whatsApp} />} to={`/drivers/${d.id}`} />, by: (d) => d.fullName },
  {
    title: "Vehicle",
    cell: (d) =>
      d.vehicle ? (
        <>
          <Plate number={d.vehicle.registrationNumber} />
          <small>{plural(d.vehicle.capacity, "seat")}</small>
        </>
      ) : (
        <span className="muted">None</span>
      ),
  },
  { title: "Joined", cell: (d) => day(d.createdAt), by: (d) => Date.parse(d.createdAt) },
  { title: "Status", cell: (d) => <Badge status={d.status} />, by: (d) => d.status },
  { title: "Actions", cell: (d) => <AccountActions user={d} />, kind: "actions" },
];

const statuses = ["Pending", "Active", "Suspended", "Rejected"];

export default function DriversPage() {
  const { data, error, reload } = useFetch<DriverRow[]>("/admin/drivers");
  const [status, setStatus] = useParam("status");

  // Drivers waiting for approval come first.
  const rows = useMemo(
    () =>
      data &&
      data.filter((d) => !status || d.status === status).sort((a, b) => Number(b.status === "Pending") - Number(a.status === "Pending")),
    [data, status],
  );
  const count = (of: string) => data?.filter((d) => d.status === of).length;

  return (
    <Page title="Drivers" lead="Approve new drivers, and look up the ones you have.">
      <Problem error={error} retry={reload} />
      <Tabs
        label="Show drivers"
        value={status}
        onChange={setStatus}
        options={[{ value: "", label: "All", count: data?.length }, ...statuses.map((s) => ({ value: s, label: s, count: count(s) }))]}
      />
      <DataTable name="drivers" rows={rows} columns={columns} id={(d) => d.id} empty="No drivers here." />
    </Page>
  );
}
