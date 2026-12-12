import { useMemo } from "react";
import { useFetch } from "../api/useFetch";
import { DataTable, type Column } from "../components/DataTable";
import { Badge, Page, Person, Phone, Problem, Tabs } from "../components/ui";
import { clock } from "../format";
import { useParam } from "../hooks";
import type { StudentRow } from "../types";

const columns: Column<StudentRow>[] = [
  { title: "Student", cell: (s) => <Person name={s.name} detail={s.school} />, by: (s) => s.name },
  {
    title: "Parent",
    cell: (s) => (
      <>
        {s.parent.fullName}
        <small>
          <Phone number={s.parent.phoneNumber} whatsApp={s.parent.whatsApp} />
        </small>
      </>
    ),
    by: (s) => s.parent.fullName,
  },
  {
    title: "Contact",
    cell: (s) => (
      <>
        <Phone number={s.primaryContactNumber} />
        <small>
          <Phone number={s.emergencyContactNumber} /> in an emergency
        </small>
      </>
    ),
  },
  {
    title: "Van",
    cell: (s) =>
      s.assignment ? (
        <>
          {s.assignment.driver}
          <small>{s.assignment.route}</small>
        </>
      ) : (
        <Badge status="NoSeat" />
      ),
    by: (s) => s.assignment?.driver ?? "",
  },
  {
    title: "Pickup",
    cell: (s) =>
      s.assignment ? (
        <>
          {clock(s.assignment.arrivalTime)}
          <small>{s.assignment.stop}</small>
        </>
      ) : (
        <span className="muted">None</span>
      ),
    by: (s) => s.assignment?.arrivalTime ?? "",
  },
];

export default function StudentsPage() {
  const { data, error, reload } = useFetch<StudentRow[]>("/admin/students");
  const [seat, setSeat] = useParam("seat");

  const withSeat = useMemo(() => data?.filter((s) => s.assignment) ?? [], [data]);
  const without = useMemo(() => data?.filter((s) => !s.assignment) ?? [], [data]);

  return (
    <Page title="Students" lead="Every child, and the van that takes them to school.">
      <Problem error={error} retry={reload} />
      <Tabs
        label="Show students"
        value={seat}
        onChange={setSeat}
        options={[
          { value: "", label: "All", count: data?.length },
          { value: "yes", label: "With a seat", count: data && withSeat.length },
          { value: "no", label: "Without a seat", count: data && without.length },
        ]}
      />
      <DataTable
        name="students"
        rows={data && (seat === "yes" ? withSeat : seat === "no" ? without : data)}
        columns={columns}
        id={(s) => s.id}
        empty="No students here."
      />
    </Page>
  );
}
