import { api } from "../api/client";
import { act } from "../api/useFetch";
import { feedback } from "../feedback";
import { money, monthName } from "../format";
import type { Subscription, User } from "../types";
import { ActionButton } from "./ui";

/** Whatever an admin can do to this account now: approve or reject, suspend, or let back in. */
export function AccountActions({ user: { id, fullName, status } }: { user: Pick<User, "id" | "fullName" | "status"> }) {
  async function reject() {
    const sure = await feedback.ask({
      title: `Reject ${fullName}?`,
      body: "They will not be able to log in. This cannot be undone.",
      action: "Reject",
      danger: true,
    });
    if (sure) await act(() => api.post(`/admin/drivers/${id}/reject`), `${fullName} was rejected.`);
  }

  async function suspend() {
    const sure = await feedback.ask({
      title: `Suspend ${fullName}?`,
      body: "They are logged out everywhere and cannot log in until you let them back in.",
      action: "Suspend",
      danger: true,
    });
    if (sure) await act(() => api.post(`/admin/users/${id}/suspend`), `${fullName} is suspended.`);
  }

  if (status === "Pending") {
    return (
      <>
        <ActionButton className="button quiet small" label={`Reject ${fullName}`} run={reject}>
          Reject
        </ActionButton>
        <ActionButton
          className="button small"
          label={`Approve ${fullName}`}
          run={() => act(() => api.post(`/admin/drivers/${id}/approve`), `${fullName} is approved and can set up routes.`)}
        >
          Approve
        </ActionButton>
      </>
    );
  }
  if (status === "Active") {
    return (
      <ActionButton className="button quiet small" label={`Suspend ${fullName}`} run={suspend}>
        Suspend
      </ActionButton>
    );
  }
  if (status === "Suspended") {
    return (
      <ActionButton
        className="button quiet small"
        label={`Reactivate ${fullName}`}
        run={() => act(() => api.post(`/admin/users/${id}/reactivate`), `${fullName} can log in again.`)}
      >
        Reactivate
      </ActionButton>
    );
  }
  return null; // there is no way back from Rejected
}

export function MarkPaid({ subscription: s, driver }: { subscription: Subscription; driver: string }) {
  if (s.status === "Completed") return null;
  const period = monthName(s.billingYear, s.billingMonth);

  async function pay() {
    const sure = await feedback.ask({
      title: `Mark ${money(s.amount)} as paid?`,
      body: `This is ${driver}'s subscription for ${period}. They are told straight away, and it cannot be undone.`,
      action: "Mark paid",
    });
    if (sure) await act(() => api.post(`/admin/subscriptions/${s.id}/mark-paid`), `${driver} has paid for ${period}.`);
  }

  return (
    <ActionButton className="button small" label={`Mark ${driver}'s ${period} subscription as paid`} run={pay}>
      Mark paid
    </ActionButton>
  );
}
