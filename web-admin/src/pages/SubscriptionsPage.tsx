import { useMemo, useRef, useState } from "react";
import { api } from "../api/client";
import { act, useFetch } from "../api/useFetch";
import { MarkPaid } from "../components/actions";
import { DataTable, type Column } from "../components/DataTable";
import { Badge, Field, MonthStepper, Page, Person, Problem, Stat, Tabs } from "../components/ui";
import { day, money, monthName, plural } from "../format";
import { useMonth, useParam } from "../hooks";
import type { SubscriptionRow } from "../types";

const columns: Column<SubscriptionRow>[] = [
  {
    title: "Driver",
    cell: ({ driver }) => <Person name={driver.fullName} detail={driver.phoneNumber} to={`/drivers/${driver.id}`} />,
    by: ({ driver }) => driver.fullName,
  },
  { title: "Amount", cell: ({ subscription: s }) => money(s.amount), by: ({ subscription: s }) => s.amount, kind: "number" },
  {
    title: "Status",
    cell: ({ subscription: s }) => <Badge status={s.status === "Pending" ? "Unpaid" : s.status} />,
    by: ({ subscription: s }) => s.status,
  },
  { title: "Paid on", cell: ({ subscription: s }) => (s.paidAt ? day(s.paidAt) : <span className="muted">Not yet</span>), by: ({ subscription: s }) => s.paidAt ?? "" },
  { title: "Actions", cell: ({ subscription, driver }) => <MarkPaid subscription={subscription} driver={driver.fullName} />, kind: "actions" },
];

const isPaid = (row: SubscriptionRow) => row.subscription.status === "Completed";
const total = (rows: SubscriptionRow[]) => rows.reduce((sum, row) => sum + row.subscription.amount, 0);

export default function SubscriptionsPage() {
  const month = useMonth();
  const period = monthName(month.year, month.month);
  const [show, setShow] = useParam("show");
  const [amount, setAmount] = useState("1500");
  const billing = useRef<HTMLDialogElement>(null);
  const { data, error, reload } = useFetch<SubscriptionRow[]>(`/admin/subscriptions?year=${month.year}&month=${month.month}`);

  const paid = useMemo(() => data?.filter(isPaid) ?? [], [data]);
  const unpaid = useMemo(() => data?.filter((row) => !isPaid(row)) ?? [], [data]);

  const bill = () =>
    act(
      () => api.post<{ created: number }>("/admin/subscriptions/generate", { year: month.year, month: month.month, amount: Number(amount) }),
      ({ created }) => (created ? `${plural(created, "driver")} billed for ${period}.` : `Every active driver is already billed for ${period}.`),
    );

  return (
    <Page
      title="Subscriptions"
      lead="What drivers pay GoSchool each month."
      actions={
        <>
          <MonthStepper {...month} />
          <button type="button" className="button" onClick={() => billing.current!.showModal()}>
            Bill drivers
          </button>
        </>
      }
    >
      <Problem error={error} retry={reload} />
      <div className="stats">
        <Stat label="Billed" value={money(total(paid) + total(unpaid))} />
        <Stat label="Paid" value={money(total(paid))} />
        <Stat label="Not paid" value={money(total(unpaid))} />
      </div>
      <Tabs
        label="Show subscriptions"
        value={show}
        onChange={setShow}
        options={[
          { value: "", label: "All", count: data?.length },
          { value: "unpaid", label: "Not paid", count: data && unpaid.length },
          { value: "paid", label: "Paid", count: data && paid.length },
        ]}
      />
      <DataTable
        name="subscriptions"
        rows={data && (show === "paid" ? paid : show === "unpaid" ? unpaid : data)}
        columns={columns}
        id={(row) => row.subscription.id}
        empty={show ? "None this month." : `No driver has been billed for ${period} yet.`}
      />

      <dialog ref={billing} className="modal" aria-labelledby="bill">
        <form method="dialog" onSubmit={bill}>
          <h1 id="bill">Bill drivers for {period}</h1>
          <p className="muted">Every active driver gets a bill and a message. Drivers already billed for this month are skipped.</p>
          <Field
            label="Amount for each driver (LKR)"
            type="number"
            inputMode="decimal"
            min={0}
            max={1000000}
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
            required
          />
          <div className="buttons">
            <button type="button" className="button quiet" onClick={() => billing.current!.close()}>
              Cancel
            </button>
            <button className="button">Bill drivers</button>
          </div>
        </form>
      </dialog>
    </Page>
  );
}
