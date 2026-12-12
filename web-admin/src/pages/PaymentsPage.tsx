import { useMemo } from "react";
import { apiOrigin } from "../api/client";
import { useFetch } from "../api/useFetch";
import { DataTable, type Column } from "../components/DataTable";
import { Badge, MonthStepper, Page, Person, Problem, Stat, Tabs } from "../components/ui";
import { day, money } from "../format";
import { useMonth, useParam } from "../hooks";
import type { PaymentRow } from "../types";

const columns: Column<PaymentRow>[] = [
  { title: "Student", cell: (row) => <Person name={row.student} detail={row.parent} />, by: (row) => row.student },
  {
    title: "Driver",
    cell: (row) => (
      <>
        {row.driver}
        <small>{row.route}</small>
      </>
    ),
    by: (row) => row.driver,
  },
  { title: "Amount", cell: ({ payment: p }) => money(p.amount), by: ({ payment: p }) => p.amount, kind: "number" },
  {
    title: "Paid by",
    cell: ({ payment: p }) => (
      <>
        {p.method === "Bank" ? "Bank transfer" : "Cash"}
        {p.slipImageUrl && (
          <small>
            <a href={p.slipImageUrl} target="_blank" rel="noreferrer">
              View slip
            </a>
          </small>
        )}
      </>
    ),
    by: ({ payment: p }) => p.method,
  },
  {
    title: "Status",
    cell: ({ payment: p }) => <Badge status={p.status === "Pending" ? "Unconfirmed" : p.status} />,
    by: ({ payment: p }) => p.status,
  },
  { title: "Paid on", cell: ({ payment: p }) => (p.paidAt ? day(p.paidAt) : <span className="muted">Not yet</span>), by: ({ payment: p }) => p.paidAt ?? "" },
  {
    title: "Invoice",
    cell: ({ payment: p }) =>
      p.invoiceUrl && (
        <a href={apiOrigin + p.invoiceUrl} target="_blank" rel="noreferrer">
          Invoice
        </a>
      ),
  },
];

const isPaid = (row: PaymentRow) => row.payment.status === "Completed";
const total = (rows: PaymentRow[]) => rows.reduce((sum, row) => sum + row.payment.amount, 0);

export default function PaymentsPage() {
  const month = useMonth();
  const [show, setShow] = useParam("show");
  const { data, error, reload } = useFetch<PaymentRow[]>(`/admin/payments?year=${month.year}&month=${month.month}`);

  const paid = useMemo(() => data?.filter(isPaid) ?? [], [data]);
  const unconfirmed = useMemo(() => data?.filter((row) => !isPaid(row)) ?? [], [data]);

  return (
    <Page title="Payments" lead="What parents pay drivers. The driver confirms each one in the app." actions={<MonthStepper {...month} />}>
      <Problem error={error} retry={reload} />
      <div className="stats">
        <Stat label="Paid" value={money(total(paid))} />
        <Stat label="Not confirmed by the driver" value={money(total(unconfirmed))} />
      </div>
      <Tabs
        label="Show payments"
        value={show}
        onChange={setShow}
        options={[
          { value: "", label: "All", count: data?.length },
          { value: "unconfirmed", label: "Not confirmed", count: data && unconfirmed.length },
          { value: "paid", label: "Paid", count: data && paid.length },
        ]}
      />
      <DataTable
        name="payments"
        rows={data && (show === "paid" ? paid : show === "unconfirmed" ? unconfirmed : data)}
        columns={columns}
        id={(row) => row.payment.id}
        empty="No payments this month."
      />
    </Page>
  );
}
