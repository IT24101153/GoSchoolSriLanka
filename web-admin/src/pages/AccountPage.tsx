import { useState, type FormEvent } from "react";
import { apiClient, errorMessage } from "../api/client";

export function AccountPage() {
  const [currentPassword, setCurrent] = useState("");
  const [newPassword, setNew] = useState("");
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function submit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setMessage(null);
    try {
      const { data } = await apiClient.post<{ message: string }>("/auth/change-password", { currentPassword, newPassword });
      setMessage(`${data.message}. Other devices have been signed out.`);
      setCurrent("");
      setNew("");
    } catch (err) {
      setError(errorMessage(err));
    }
  }

  return (
    <section>
      <h1>Account</h1>
      <h2>Change password</h2>
      <form onSubmit={submit}>
        <label>
          Current password
          <input id="current" type="password" autoComplete="current-password" value={currentPassword} onChange={(e) => setCurrent(e.target.value)} required />
        </label>
        <label>
          New password (6+ characters)
          <input id="new" type="password" autoComplete="new-password" minLength={6} value={newPassword} onChange={(e) => setNew(e.target.value)} required />
        </label>
        <button type="submit">Change password</button>
      </form>
      {message && <p>{message}</p>}
      {error && <p role="alert">{error}</p>}
    </section>
  );
}
