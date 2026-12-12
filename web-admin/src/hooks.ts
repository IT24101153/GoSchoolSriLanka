import { useState, type FormEvent } from "react";
import { useSearchParams } from "react-router-dom";
import { errorMessage } from "./api/client";

/** A choice kept in the page's address, so a filtered page survives a reload and can be linked to. */
export function useParam(name: string): [string, (value: string) => void] {
  const [params, setParams] = useSearchParams();
  function set(value: string) {
    const next = new URLSearchParams(params);
    if (value) next.set(name, value);
    else next.delete(name);
    setParams(next, { replace: true });
  }
  return [params.get(name) ?? "", set];
}

/** The month a page is showing: this month, unless the address says another. */
export function useMonth() {
  const [param, setParam] = useParam("month");
  const [now] = useState(() => new Date());
  const [year, month] = /^\d{4}-\d{2}$/.test(param) ? param.split("-").map(Number) : [now.getFullYear(), now.getMonth() + 1];

  function go(steps: number) {
    const date = new Date(year, month - 1 + steps);
    const isNow = date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth();
    setParam(isNow ? "" : `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}`);
  }
  return { year, month, go };
}

/** Sends a form: no double sends, and the reason if it fails. */
export function useSubmit(send: () => Promise<void>) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    setError(null);
    try {
      await send();
    } catch (err) {
      setError(errorMessage(err));
    } finally {
      setBusy(false);
    }
  }
  return { busy, error, onSubmit };
}
