import { useId, useState, type ComponentProps, type ReactNode } from "react";
import { Link } from "react-router-dom";
import { clock, day, monthName, plural, smallPhoto, whatsAppLink } from "../format";
import type { useMonth } from "../hooks";
import type { Stop, SubscriptionState } from "../types";
import { Icon } from "./Icon";
import type { IconName } from "./icons";

// --- Pages ---

export function Page({ title, lead, actions, children }: { title: string; lead?: ReactNode; actions?: ReactNode; children?: ReactNode }) {
  return (
    <>
      <title>{`${title} - GoSchool Admin`}</title>
      <div className="page-head">
        <div>
          <h1>{title}</h1>
          {lead && <p className="muted">{lead}</p>}
        </div>
        {actions && <div className="page-actions">{actions}</div>}
      </div>
      {children}
    </>
  );
}

/** Why the page could not load, with a way to try again. Shows nothing when all is well. */
export function Problem({ error, retry }: { error: string | null; retry: () => void }) {
  if (!error) return null;
  return (
    <div className="notice bad" role="alert">
      <Icon name="alert" />
      <p>{error}</p>
      <button type="button" className="button quiet small" onClick={retry}>
        Try again
      </button>
    </div>
  );
}

export function Loading() {
  return (
    <div className="bones" aria-busy="true">
      <span className="sr-only">Loading</span>
      <i />
      <i />
      <i />
      <i />
    </div>
  );
}

export function Empty({ icon = "empty", children }: { icon?: IconName; children: ReactNode }) {
  return (
    <div className="empty">
      <Icon name={icon} size={32} />
      <p>{children}</p>
    </div>
  );
}

export function NotFound() {
  return (
    <Page title="Page not found">
      <p>
        There is nothing at this address. <Link to="/">Go to the dashboard</Link>
      </p>
    </Page>
  );
}

// --- People, vans and statuses ---

export function Person({ name, detail, to }: { name: string; detail?: ReactNode; to?: string }) {
  return (
    <span className="person">
      <span className="avatar" aria-hidden="true">
        {[...name.trim()][0]?.toUpperCase()}
      </span>
      <span>
        {to ? <Link to={to}>{name}</Link> : name}
        {detail && <small>{detail}</small>}
      </span>
    </span>
  );
}

export function Phone({ number, whatsApp }: { number: string; whatsApp?: string }) {
  return (
    <>
      <a href={`tel:${number}`}>{number}</a>
      {whatsApp && (
        <a className="whatsapp" href={whatsAppLink(whatsApp)} target="_blank" rel="noreferrer" aria-label={`WhatsApp ${number}`}>
          <Icon name="whatsapp" size={18} />
        </a>
      )}
    </>
  );
}

/** "Paid until 9 Jan 2027", "3 days overdue" or "Never paid". */
export function PaidUntil({ state }: { state: SubscriptionState }) {
  if (state.daysOverdue) return <span>{plural(state.daysOverdue, "day")} overdue</span>;
  if (state.paidUntil) return <span>Paid until {day(state.paidUntil)}</span>;
  return <span className="muted">Never paid</span>;
}

export const Plate = ({ number }: { number: string }) => <span className="plate">{number}</span>;

const looks: Record<string, [tone: string, icon: IconName, word: string]> = {
  Active: ["good", "done", "Active"],
  Approved: ["good", "done", "Approved"],
  Completed: ["good", "done", "Paid"],
  Pending: ["wait", "wait", "Pending"],
  Unpaid: ["wait", "wait", "Not paid"],
  Unconfirmed: ["wait", "wait", "Not confirmed"],
  Overdue: ["bad", "alert", "Overdue"],
  NotActive: ["wait", "alert", "Not active"],
  Waiting: ["wait", "wait", "Receipt to check"],
  Suspended: ["bad", "block", "Suspended"],
  Rejected: ["calm", "no", "Rejected"],
  NoSeat: ["calm", "seat", "No seat"],
};

export function Badge({ status }: { status: string }) {
  const [tone, icon, word] = looks[status];
  return (
    <span className={`badge ${tone}`}>
      <Icon name={icon} size={16} /> {word}
    </span>
  );
}

/** Uploaded photos as small pictures; each opens the full-size one. */
export function Photos({ urls, of }: { urls: string[]; of: string }) {
  if (urls.length === 0) return <span className="muted">No photos</span>;
  return (
    <span className="photos">
      {urls.map((url, i) => (
        <a key={url} href={url} target="_blank" rel="noreferrer">
          <img src={smallPhoto(url)} alt={`Photo ${i + 1} of ${of}`} width={64} height={48} loading="lazy" />
        </a>
      ))}
    </span>
  );
}

export function Stars({ rating }: { rating: number }) {
  return (
    <span className="stars">
      <Icon name="star" size={18} /> {rating}
      <span className="sr-only"> out of 5</span>
    </span>
  );
}

/** A route's stops in order, like a timetable. Each address opens on a map. */
export function Stops({ stops }: { stops: Stop[] }) {
  if (stops.length === 0) return <p className="muted">No stops yet.</p>;
  return (
    <ol className="stops">
      {stops.map((s) => (
        <li key={s.id}>
          <time>{clock(s.arrivalTime)}</time>
          <div>
            {s.school}
            <a href={`https://www.google.com/maps/search/?api=1&query=${s.latitude},${s.longitude}`} target="_blank" rel="noreferrer">
              {s.pickupAddress}
            </a>
          </div>
        </li>
      ))}
    </ol>
  );
}

// --- Numbers ---

export function Stat({ label, value, icon, to }: { label: string; value: ReactNode; icon?: IconName; to?: string }) {
  const body = (
    <>
      {icon && <Icon name={icon} size={22} />}
      <strong>{value}</strong>
      <span>{label}</span>
    </>
  );
  return to ? (
    <Link className="card stat" to={to}>
      {body}
    </Link>
  ) : (
    <div className="card stat">{body}</div>
  );
}

export function Meter({ value, max, label }: { value: number; max: number; label: string }) {
  return (
    <div className="meter" role="meter" aria-label={label} aria-valuenow={value} aria-valuemin={0} aria-valuemax={max}>
      <i style={{ width: `${max > 0 ? Math.min(100, (value / max) * 100) : 0}%` }} />
    </div>
  );
}

// --- Choices ---

export function Tabs({ label, value, onChange, options }: {
  label: string;
  value: string;
  onChange: (value: string) => void;
  options: { value: string; label: string; count?: number | null }[]; // no count while loading
}) {
  return (
    <div className="tabs" role="group" aria-label={label}>
      {options.map((o) => (
        <button key={o.value} type="button" aria-pressed={o.value === value} onClick={() => onChange(o.value)}>
          {o.label}{" "}
          {o.count != null && <span>{o.count}</span>}
        </button>
      ))}
    </div>
  );
}

export function MonthStepper({ year, month, go }: ReturnType<typeof useMonth>) {
  return (
    <div className="stepper" role="group" aria-label="Month">
      <button type="button" aria-label="Previous month" onClick={() => go(-1)}>
        <Icon name="left" size={24} />
      </button>
      <span aria-live="polite">{monthName(year, month)}</span>
      <button type="button" aria-label="Next month" onClick={() => go(1)}>
        <Icon name="right" size={24} />
      </button>
    </div>
  );
}

/** A button for something that takes a moment. Pressing it twice does it once. */
export function ActionButton({ run, className = "button", label, children }: {
  run: () => Promise<unknown>;
  className?: string;
  label?: string;
  children: ReactNode;
}) {
  const [busy, setBusy] = useState(false);
  async function press() {
    if (busy) return;
    setBusy(true);
    try {
      await run();
    } finally {
      setBusy(false);
    }
  }
  return (
    <button type="button" className={className} aria-label={label} aria-disabled={busy} onClick={press}>
      {children}
    </button>
  );
}

// --- Forms ---

export function Field({ label, hint, ...input }: { label: string; hint?: string } & ComponentProps<"input">) {
  const id = useId();
  return (
    <div className="field">
      <label htmlFor={id}>{label}</label>
      <input id={id} aria-describedby={hint ? `${id}-hint` : undefined} {...input} />
      {hint && <small id={`${id}-hint`}>{hint}</small>}
    </div>
  );
}

export function PasswordField({ label, hint, ...input }: { label: string; hint?: string } & ComponentProps<"input">) {
  const [shown, setShown] = useState(false);
  const id = useId();
  return (
    <div className="field">
      <label htmlFor={id}>{label}</label>
      <div className="password">
        <input id={id} type={shown ? "text" : "password"} aria-describedby={hint ? `${id}-hint` : undefined} {...input} />
        <button type="button" aria-label={shown ? "Hide password" : "Show password"} onClick={() => setShown(!shown)}>
          <Icon name={shown ? "hide" : "show"} size={22} />
        </button>
      </div>
      {hint && <small id={`${id}-hint`}>{hint}</small>}
    </div>
  );
}

export function FormError({ error }: { error: string | null }) {
  return (
    <div role="alert">
      {error && (
        <p className="notice bad">
          <Icon name="alert" /> {error}
        </p>
      )}
    </div>
  );
}
