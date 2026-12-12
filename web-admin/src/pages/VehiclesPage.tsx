import { useFetch } from "../api/useFetch";
import { DataTable, type Column } from "../components/DataTable";
import { Badge, Page, Person, Photos, Plate, Problem } from "../components/ui";
import type { VehicleRow } from "../types";

const columns: Column<VehicleRow>[] = [
  { title: "Number plate", cell: (v) => <Plate number={v.registrationNumber} />, by: (v) => v.registrationNumber },
  { title: "Seats", cell: (v) => v.capacity, by: (v) => v.capacity, kind: "number" },
  {
    title: "Driver",
    cell: (v) => <Person name={v.driver.fullName} detail={v.driver.phoneNumber} to={`/drivers/${v.driver.id}`} />,
    by: (v) => v.driver.fullName,
  },
  { title: "Driver status", cell: (v) => <Badge status={v.driver.status} />, by: (v) => v.driver.status },
  { title: "Vehicle approval", cell: (v) => <Badge status={v.approvalStatus === "Active" ? "Approved" : v.approvalStatus} />, by: (v) => v.approvalStatus },
  { title: "Photos", cell: (v) => <Photos urls={v.photoUrls} of={v.registrationNumber} /> },
];

export default function VehiclesPage() {
  const { data, error, reload } = useFetch<VehicleRow[]>("/admin/vehicles");
  return (
    <Page title="Vehicles" lead="Every van that drivers have registered.">
      <Problem error={error} retry={reload} />
      <DataTable name="vehicles" rows={data} columns={columns} id={(v) => v.id} empty="No vehicles yet." />
    </Page>
  );
}
