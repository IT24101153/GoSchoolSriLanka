import { useMemo, useRef, useState } from "react";
import { api, apiOrigin } from "../api/client";
import { act, useFetch } from "../api/useFetch";
import { SubscriptionActions } from "../components/actions";
import { DataTable, type Column } from "../components/DataTable";
import { Badge, Field, Page, PaidUntil, Person, Problem, Stat, Tabs } from "../components/ui";
import { day, money } from "../format";
import { useParam } from "../hooks";
import type { MemberRow, Settings, Subscriptions } from "../types";

type PaymentRow = Subscriptions["payments"][number];

const memberColumns = (price: number): Column<MemberRow>[] => [
  {
    title: "Driver",
    cell: ({ driver }) => <Person name={driver.fullName} detail={driver.phoneNumber} to={`/drivers/${driver.id}`} />,
    by: ({ driver }) => driver.fullName,
  },
  {
    title: "Status",
    cell: ({ state, waiting }) => (
      <>
        <Badge status={state.status} />
        {waiting && <Badge status="Waiting" />}
      </>
    ),
    by: ({ state }) => state.status,
  },
  { title: "Paid until", cell: ({ state }) => <PaidUntil state={state} />, by: ({ state }) => state.paidUntil ?? "" },
  { title: "Actions", cell: (row) => <SubscriptionActions row={row} price={price} />, kind: "actions" },
];

const paymentColumns: Column<PaymentRow>[] = [
  { title: "Driver", cell: ({ driver }) => <Person name={driver.fullName} to={`/drivers/${driver.id}`} />, by: ({ driver }) => driver.fullName },
  { title: "Amount", cell: ({ payment: p }) => money(p.amount), by: ({ payment: p }) => p.amount, kind: "number" },
  {
    title: "Paid by",
    cell: ({ payment: p }) => (
      <>
        {p.method === "Bank" ? "Bank transfer" : "Cash"}
        {p.slipImageUrl && (
          <small>
            <a href={p.slipImageUrl} target="_blank" rel="noreferrer">
              View receipt
            </a>
          </small>
        )}
      </>
    ),
    by: ({ payment: p }) => p.method,
  },
  {
    title: "Covers",
    cell: ({ payment: p }) => (p.coversFrom && p.coversTo ? `${day(p.coversFrom)} to ${day(p.coversTo)}` : ""),
    by: ({ payment: p }) => p.coversFrom ?? "",
  },
  { title: "Approved on", cell: ({ payment: p }) => (p.paidAt ? day(p.paidAt) : ""), by: ({ payment: p }) => p.paidAt ?? "" },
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

const shows: Record<string, (row: MemberRow) => boolean> = {
  waiting: (row) => row.waiting !== null,
  "not-active": (row) => row.state.status === "NotActive",
  suspended: (row) => row.state.status === "Suspended",
  active: (row) => row.state.status === "Active",
};

export default function SubscriptionsPage() {
  const [show, setShow] = useParam("show");
  const { data, error, reload } = useFetch<Subscriptions>("/admin/subscriptions");
  const settings = useFetch<Settings>("/admin/settings");
  const [price, setPrice] = useState("");
  const pricing = useRef<HTMLDialogElement>(null);

  const columns = useMemo(() => memberColumns(data?.price ?? 0), [data?.price]);
  const count = (key: string) => data?.drivers.filter(shows[key]).length;
  const rows = data && (shows[show] ? data.drivers.filter(shows[show]) : data.drivers);

  function openPricing() {
    if (!data || !settings.data) return; // the save sends the other settings back, so wait for them
    setPrice(String(data?.price ?? ""));
    pricing.current!.showModal();
  }

  const savePrice = () =>
    act(
      () => api.put("/admin/settings", { ...settings.data, subscriptionPrice: Number(price) }),
      `The price is now ${money(Number(price))}. Drivers pay it from their next payment.`,
    );

  return (
    <Page
      title="Subscriptions"
      lead={data ? `Drivers pay GoSchool ${money(data.price)} for every 30 days.` : "What drivers pay GoSchool."}
      actions={
        <button type="button" className="button" onClick={openPricing} aria-disabled={!data || !settings.data}>
          Change price
        </button>
      }
    >
      <Problem error={error ?? settings.error} retry={() => [reload, settings.reload].forEach((r) => r())} />
      <div className="stats">
        <Stat label="Receipts to check" value={count("waiting") ?? "–"} icon="wait" />
        <Stat label="Paid up" value={count("active") ?? "–"} icon="done" />
        <Stat label="Not active" value={count("not-active") ?? "–"} icon="alert" />
        <Stat label="Suspended" value={count("suspended") ?? "–"} icon="block" />
      </div>
      <Tabs
        label="Show drivers"
        value={show}
        onChange={setShow}
        options={[
          { value: "waiting", label: "Waiting for approval", count: count("waiting") },
          { value: "not-active", label: "Not active", count: count("not-active") },
          { value: "suspended", label: "Suspended", count: count("suspended") },
          { value: "active", label: "Active", count: count("active") },
          { value: "", label: "All", count: data?.drivers.length },
        ]}
      />
      <DataTable name="drivers" rows={rows ?? null} columns={columns} id={(row) => row.driver.id} empty={show ? "No driver here." : "No approved driver yet."} />

      <h2>Payments received</h2>
      <DataTable name="payments" rows={data?.payments ?? null} columns={paymentColumns} id={(row) => row.payment.id} empty="No payment approved yet." />

      <dialog ref={pricing} className="modal" aria-labelledby="pricing" closedby="any">
        <form method="dialog" onSubmit={savePrice}>
          <h1 id="pricing">Change the subscription price</h1>
          <p className="muted">Every driver pays the new price from their next payment. Payments already made stay as they are.</p>
          <Field
            label="Price for 30 days (LKR)"
            type="number"
            inputMode="decimal"
            min={0}
            max={1000000}
            value={price}
            onChange={(e) => setPrice(e.target.value)}
            required
          />
          <div className="buttons">
            <button type="button" className="button quiet" onClick={() => pricing.current!.close()}>
              Cancel
            </button>
            <button className="button">Save price</button>
          </div>
        </form>
      </dialog>
    </Page>
  );
}
