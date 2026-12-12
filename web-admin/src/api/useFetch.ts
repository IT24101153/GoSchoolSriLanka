import { useEffect, useSyncExternalStore } from "react";
import { feedback } from "../feedback";
import { api, errorMessage } from "./client";

type Answer = { data: unknown; error: string | null };

// The last answer for every path, so a page you come back to shows at once while a fresh copy loads.
const answers = new Map<string, Answer>();
const newest = new Map<string, object>(); // the latest request still on its way for each path
const onScreen = new Map<string, number>(); // how many components are showing each path
const listeners = new Set<() => void>();

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => void listeners.delete(listener);
}

async function load(path: string) {
  const request = {};
  newest.set(path, request);
  let answer: Answer;
  try {
    answer = { data: await api.get(path), error: null };
  } catch (e) {
    answer = { data: answers.get(path)?.data ?? null, error: errorMessage(e) };
  }
  if (newest.get(path) !== request) return; // asked again since: a slow old answer must not replace a newer one
  newest.delete(path);
  answers.set(path, answer);
  for (const listener of listeners) listener();
}

export function useFetch<T>(path: string) {
  const answer = useSyncExternalStore(subscribe, () => answers.get(path));

  useEffect(() => {
    onScreen.set(path, (onScreen.get(path) ?? 0) + 1);
    if (!newest.has(path)) void load(path);
    return () => {
      const left = onScreen.get(path)! - 1;
      if (left > 0) onScreen.set(path, left);
      else onScreen.delete(path);
    };
  }, [path]);

  return { data: (answer?.data ?? null) as T | null, error: answer?.error ?? null, reload: () => load(path) };
}

/** Throws away everything loaded so far: the next person to log in must not see it. */
export function forgetAll() {
  answers.clear();
  newest.clear();
}

/** Makes a change, brings everything on screen up to date, and says how it went. */
export async function act<T>(run: () => Promise<T>, done: string | ((result: T) => string)) {
  try {
    const result = await run();
    await Promise.all([...onScreen.keys()].map(load));
    feedback.tell({ text: typeof done === "string" ? done : done(result) });
  } catch (e) {
    feedback.tell({ text: errorMessage(e), bad: true });
  }
}
