import { useState, type FormEvent } from "react";
import { useNavigate } from "react-router-dom";
import { apiClient, errorMessage } from "../api/client";
import type { User } from "../types";

// "forgot" asks for the email, "reset" takes the emailed code and a new password.
type Mode = "login" | "forgot" | "reset";

export function LoginPage() {
  const navigate = useNavigate();
  const [mode, setMode] = useState<Mode>("login");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [code, setCode] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  function go(next: Mode, message: string | null = null) {
    setMode(next);
    setError(null);
    setNotice(message);
    setPassword("");
    setCode("");
  }

  async function submit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    try {
      if (mode === "forgot") {
        const { data } = await apiClient.post<{ message: string }>("/auth/forgot-password", { email });
        go("reset", data.message);
      } else if (mode === "reset") {
        const { data } = await apiClient.post<{ message: string }>("/auth/reset-password", { email, code, newPassword: password });
        go("login", data.message);
      } else {
        const { data } = await apiClient.post<{ token: string; user: User }>("/auth/login", { email, password });
        if (data.user.role !== "Admin") {
          setError("This portal is for admin accounts only");
          return;
        }
        localStorage.setItem("token", data.token);
        navigate("/");
      }
    } catch (err) {
      setError(errorMessage(err));
    }
  }

  return (
    <section className="login">
      <div>
        <div className="brand">GoSchool</div>
        <h1>{mode === "login" ? "Admin sign in" : "Reset password"}</h1>
        {notice && <p>{notice}</p>}
        <form onSubmit={submit}>
          <label>
            Email
            <input id="email" type="email" value={email} onChange={(e) => setEmail(e.target.value)} required />
          </label>
          {mode === "reset" && (
            <label>
              6-digit code
              <input id="code" inputMode="numeric" autoComplete="one-time-code" value={code} onChange={(e) => setCode(e.target.value)} required />
            </label>
          )}
          {mode !== "forgot" && (
            <label>
              {mode === "reset" ? "New password (6+ characters)" : "Password"}
              <input
                id="password"
                type="password"
                minLength={mode === "reset" ? 6 : undefined}
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                required
              />
            </label>
          )}
          <button type="submit">{mode === "login" ? "Log in" : mode === "forgot" ? "Send code" : "Reset password"}</button>
          <button type="button" className="ghost" onClick={() => go(mode === "login" ? "forgot" : "login")}>
            {mode === "login" ? "Forgot password?" : "Back to sign in"}
          </button>
        </form>
        {error && <p role="alert">{error}</p>}
      </div>
    </section>
  );
}
