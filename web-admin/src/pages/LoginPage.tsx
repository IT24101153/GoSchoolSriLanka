import { useState } from "react";
import { useNavigate } from "react-router-dom";
import { api } from "../api/client";
import { Icon } from "../components/Icon";
import { Field, FormError, PasswordField } from "../components/ui";
import { useSubmit } from "../hooks";
import type { User } from "../types";

// "forgot" asks for the email, "reset" takes the emailed code and a new password.
type Mode = "login" | "forgot" | "reset";

const words = {
  login: { title: "Welcome back", lead: "Log in to the GoSchool admin portal.", button: "Log in" },
  forgot: { title: "Reset your password", lead: "We will email you a 6-digit code.", button: "Send code" },
  reset: { title: "Choose a new password", lead: "", button: "Save password" },
};

export default function LoginPage() {
  const navigate = useNavigate();
  const [mode, setMode] = useState<Mode>("login");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [code, setCode] = useState("");
  const [notice, setNotice] = useState<string | null>(null);

  function go(next: Mode, message: string | null = null) {
    setMode(next);
    setNotice(message);
    setPassword("");
    setCode("");
  }

  const { busy, error, onSubmit } = useSubmit(async () => {
    if (mode === "forgot") {
      const { message } = await api.post<{ message: string }>("/auth/forgot-password", { email });
      go("reset", message);
    } else if (mode === "reset") {
      const { message } = await api.post<{ message: string }>("/auth/reset-password", { email, code, newPassword: password });
      go("login", message);
    } else {
      const { token, user } = await api.post<{ token: string; user: User }>("/auth/login", { email, password });
      if (user.role !== "Admin") throw new Error("This portal is for admin accounts only");
      localStorage.setItem("token", token);
      navigate("/");
    }
  });

  return (
    <div className="login">
      <title>{`${words[mode].title} - GoSchool Admin`}</title>
      <header className="login-brand">
        <p>GoSchool</p>
        <div className="journey" aria-hidden="true">
          <Icon name="home" size={30} />
          <i />
          <span>
            <Icon name="van" size={34} />
          </span>
          <i />
          <Icon name="student" size={30} />
        </div>
        <p>Every van, driver and payment in one place.</p>
      </header>

      <main>
        <form key={mode} onSubmit={onSubmit}>
          <h1>{words[mode].title}</h1>
          {words[mode].lead && <p className="muted">{words[mode].lead}</p>}
          {notice && (
            <p className="notice good" role="status">
              <Icon name="done" /> {notice}
            </p>
          )}
          <FormError error={error} />

          <Field label="Email" type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} required />
          {mode === "reset" && (
            <Field
              label="6-digit code"
              inputMode="numeric"
              autoComplete="one-time-code"
              value={code}
              onChange={(e) => setCode(e.target.value)}
              required
            />
          )}
          {mode !== "forgot" && (
            <PasswordField
              label={mode === "reset" ? "New password" : "Password"}
              hint={mode === "reset" ? "At least 6 characters" : undefined}
              autoComplete={mode === "reset" ? "new-password" : "current-password"}
              minLength={mode === "reset" ? 6 : undefined}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
            />
          )}

          <button type="submit" className="button" aria-disabled={busy}>
            {busy ? "One moment…" : words[mode].button}
          </button>
          <button type="button" className="button plain" onClick={() => go(mode === "login" ? "forgot" : "login")}>
            {mode === "login" ? "Forgot your password?" : "Back to log in"}
          </button>
        </form>
      </main>
    </div>
  );
}
