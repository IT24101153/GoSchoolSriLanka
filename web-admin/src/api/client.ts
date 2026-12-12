const baseUrl: string = import.meta.env.VITE_API_BASE_URL ?? "http://localhost:5133/api";
/** The server itself, for pages it serves outside the API, like invoices. */
export const apiOrigin = baseUrl.replace(/\/api\/?$/, "");

// The server explains a failure as { message }, or as { errors } with a list for each field it did not like.
function reason(body: { message?: string; errors?: Record<string, string[]>; title?: string } | null) {
  return body?.message ?? (body?.errors && Object.values(body.errors).flat().join(" ")) ?? body?.title;
}

async function send<T>(method: string, path: string, data?: unknown): Promise<T> {
  const headers = new Headers();
  const token = localStorage.getItem("token");
  if (token) headers.set("Authorization", `Bearer ${token}`);
  if (data !== undefined) headers.set("Content-Type", "application/json");

  const response = await fetch(baseUrl + path, { method, headers, body: JSON.stringify(data) }).catch(() => {
    throw new Error("Could not reach the server. Check your connection and try again.");
  });
  const body = await response.json().catch(() => null); // nothing to read in a 204, or in a proxy's error page
  if (response.ok) return body as T;

  if (response.status === 401 && window.location.pathname !== "/login") {
    localStorage.removeItem("token");
    window.location.assign("/login");
  }
  throw new Error(reason(body) ?? `The server could not do that (error ${response.status}).`);
}

export const api = {
  get: <T>(path: string) => send<T>("GET", path),
  post: <T>(path: string, data?: unknown) => send<T>("POST", path, data),
  put: <T>(path: string, data: unknown) => send<T>("PUT", path, data),
};

export function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}
