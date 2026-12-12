import { useRef, useState } from "react";
import { api } from "../api/client";
import { act, useFetch } from "../api/useFetch";
import { Icon } from "../components/Icon";
import { Field, FormError, Loading, Page, PasswordField, Problem } from "../components/ui";
import { useSubmit } from "../hooks";
import type { User } from "../types";

function Details({ user }: { user: User }) {
  const [fullName, setFullName] = useState(user.fullName);
  const [phoneNumber, setPhoneNumber] = useState(user.phoneNumber);
  const { busy, onSubmit } = useSubmit(() => act(() => api.put("/auth/profile", { fullName, phoneNumber }), "Your details are saved."));

  return (
    <form className="card" onSubmit={onSubmit}>
      <h2>Your details</h2>
      <Field label="Name" autoComplete="name" value={fullName} onChange={(e) => setFullName(e.target.value)} required />
      <Field label="Phone number" type="tel" autoComplete="tel" value={phoneNumber} onChange={(e) => setPhoneNumber(e.target.value)} required />
      <Field label="Email" type="email" value={user.email} readOnly hint="Your email cannot be changed here." />
      <button type="submit" className="button" aria-disabled={busy}>
        Save
      </button>
    </form>
  );
}

function ChangePassword() {
  const [currentPassword, setCurrent] = useState("");
  const [newPassword, setNew] = useState("");
  const [done, setDone] = useState<string | null>(null);
  const form = useRef<HTMLFormElement>(null);
  const { busy, error, onSubmit } = useSubmit(async () => {
    setDone(null);
    const { message } = await api.post<{ message: string }>("/auth/change-password", { currentPassword, newPassword });
    setDone(`${message}. Other devices have been signed out.`);
    form.current!.reset(); // or the boxes turn red for being empty again
    setCurrent("");
    setNew("");
  });

  return (
    <form ref={form} className="card" onSubmit={onSubmit}>
      <h2>Change password</h2>
      <div role="status">
        {done && (
          <p className="notice good">
            <Icon name="done" /> {done}
          </p>
        )}
      </div>
      <FormError error={error} />
      <PasswordField label="Current password" autoComplete="current-password" value={currentPassword} onChange={(e) => setCurrent(e.target.value)} required />
      <PasswordField
        label="New password"
        hint="At least 6 characters"
        autoComplete="new-password"
        minLength={6}
        value={newPassword}
        onChange={(e) => setNew(e.target.value)}
        required
      />
      <button type="submit" className="button" aria-disabled={busy}>
        Change password
      </button>
    </form>
  );
}

export default function AccountPage() {
  const { data, error, reload } = useFetch<{ user: User }>("/auth/me");
  return (
    <Page title="My account">
      <Problem error={error} retry={reload} />
      <div className="tiles">
        {data ? <Details user={data.user} /> : <Loading />}
        <ChangePassword />
      </div>
    </Page>
  );
}
