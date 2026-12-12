import { useMemo } from "react";
import { Link } from "react-router-dom";
import { useFetch } from "../api/useFetch";
import { AccountActions } from "../components/actions";
import { DataTable, type Column } from "../components/DataTable";
import { Badge, Page, Person, Phone, Problem, Tabs } from "../components/ui";
import { useParam } from "../hooks";
import type { User } from "../types";

const columns: Column<User>[] = [
  {
    title: "Name",
    cell: (u) => <Person name={u.fullName} detail={u.email} to={u.role === "Driver" ? `/drivers/${u.id}` : undefined} />,
    by: (u) => u.fullName,
  },
  { title: "Role", cell: (u) => u.role, by: (u) => u.role },
  { title: "Phone", cell: (u) => <Phone number={u.phoneNumber} whatsApp={u.whatsApp} /> },
  { title: "Status", cell: (u) => <Badge status={u.status} />, by: (u) => u.status },
  {
    title: "Actions",
    // Approving is done from the driver's own page, where their van and photos are.
    cell: (u) =>
      u.status === "Pending" ? (
        <Link className="button quiet small" to={`/drivers/${u.id}`}>
          Review
        </Link>
      ) : (
        <AccountActions user={u} />
      ),
    kind: "actions",
  },
];

export default function UsersPage() {
  const { data, error, reload } = useFetch<User[]>("/admin/users");
  const [role, setRole] = useParam("role");
  const rows = useMemo(() => data && data.filter((u) => !role || u.role === role), [data, role]);
  const count = (of: string) => data?.filter((u) => u.role === of).length;

  return (
    <Page title="User access" lead="Suspend an account, or let someone back in.">
      <Problem error={error} retry={reload} />
      <Tabs
        label="Show users"
        value={role}
        onChange={setRole}
        options={[
          { value: "", label: "All", count: data?.length },
          { value: "Driver", label: "Drivers", count: count("Driver") },
          { value: "Parent", label: "Parents", count: count("Parent") },
        ]}
      />
      <DataTable name="users" rows={rows} columns={columns} id={(u) => u.id} empty="No one here yet." />
    </Page>
  );
}
