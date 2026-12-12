import { api } from "../api/client";
import { act } from "../api/useFetch";
import { feedback } from "../feedback";
import { useRef } from "react";
import { day, money, whatsAppLink } from "../format";
import type { MemberRow, User } from "../types";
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
      body: "They are logged out everywhere. A driver can log in again only to pay their subscription; anyone else cannot log in until you let them back in.",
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

/** What the admin can do about one driver's GoSchool subscription. */
export function SubscriptionActions({ row: { driver, state, waiting }, price }: { row: MemberRow; price: number }) {
  const receipt = useRef<HTMLDialogElement>(null);
  const name = driver.fullName;

  async function cash() {
    const sure = await feedback.ask({
      title: `Record ${money(price)} cash from ${name}?`,
      body: "It counts as approved: they are paid for 30 more days and get an invoice. It cannot be undone.",
      action: "Record cash",
    });
    if (sure) await act(() => api.post(`/admin/drivers/${driver.id}/subscription/cash`), `${name} is paid for 30 more days.`);
  }

  async function suspend() {
    const sure = await feedback.ask({
      title: `Suspend ${name}?`,
      body: "They are logged out. When they log in again they only see a screen asking them to pay. Approving their payment lets them back in.",
      action: "Suspend",
      danger: true,
    });
    if (sure) await act(() => api.post(`/admin/users/${driver.id}/suspend`), `${name} is suspended.`);
  }

  const decide = (verdict: "approve" | "reject") => {
    receipt.current!.close();
    return act(
      () => api.post(`/admin/subscriptions/${waiting!.id}/${verdict}`),
      verdict === "approve" ? `${name} is paid for 30 more days.` : `The receipt was rejected and ${name} was told.`,
    );
  };

  return (
    <>
      {waiting ? (
        <button type="button" className="button small" onClick={() => receipt.current!.showModal()}>
          Check receipt
        </button>
      ) : (
        <ActionButton className="button quiet small" label={`Record cash from ${name}`} run={cash}>
          Record cash
        </ActionButton>
      )}
      {state.status !== "Active" && (
        <ActionButton
          className="button quiet small"
          label={`Remind ${name} in the app`}
          run={() => act(() => api.post(`/admin/drivers/${driver.id}/remind`), `${name} was reminded in the app.`)}
        >
          Remind
        </ActionButton>
      )}
      {driver.whatsApp && (
        <a
          className="button quiet small"
          href={whatsAppLink(driver.whatsApp, `Hello ${name}, please pay your GoSchool subscription of ${money(price)}. Thank you.`)}
          target="_blank"
          rel="noreferrer"
          aria-label={`WhatsApp ${name}`}
        >
          WhatsApp
        </a>
      )}
      {driver.status === "Active" && (
        <ActionButton className="button quiet small" label={`Suspend ${name}`} run={suspend}>
          Suspend
        </ActionButton>
      )}

      {waiting && (
        <dialog ref={receipt} className="modal" aria-labelledby={`receipt-${waiting.id}`} closedby="any">
          <form method="dialog">
            <h1 id={`receipt-${waiting.id}`}>
              {name} paid {money(waiting.amount)}
            </h1>
            <p className="muted">Sent {day(waiting.submittedAt)}. Approve it once the money is in GoSchool&apos;s bank account.</p>
            {waiting.slipImageUrl && (
              <a href={waiting.slipImageUrl} target="_blank" rel="noreferrer">
                <img className="receipt" src={waiting.slipImageUrl} alt={`Receipt from ${name}`} />
              </a>
            )}
            <div className="buttons">
              <button type="button" className="button quiet" onClick={() => decide("reject")}>
                Reject
              </button>
              <button type="button" className="button" onClick={() => decide("approve")}>
                Approve
              </button>
            </div>
          </form>
        </dialog>
      )}
    </>
  );
}
