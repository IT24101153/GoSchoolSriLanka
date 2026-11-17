import { useState, type ReactNode } from "react";

const PAGE_SIZE = 25;

type Flat = Record<string, string>;

function flatten(value: unknown, prefix: string, out: Flat) {
  if (value !== null && typeof value === "object") {
    for (const [key, child] of Object.entries(value)) flatten(child, prefix ? `${prefix}.${key}` : key, out);
  } else {
    out[prefix] = value == null ? "" : String(value);
  }
}

function csvCell(text: string) {
  // Names and comments are typed by users; a leading = + - @ would run as a formula when the file is opened in Excel.
  const safe = /^[=+\-@]/.test(text) ? `'${text}` : text;
  return `"${safe.replaceAll('"', '""')}"`;
}

function download(name: string, rows: unknown[]) {
  const flat = rows.map((row) => {
    const out: Flat = {};
    flatten(row, "", out);
    return out;
  });
  const columns = [...new Set(flat.flatMap((row) => Object.keys(row)))];
  const lines = [columns.map(csvCell).join(","), ...flat.map((row) => columns.map((c) => csvCell(row[c] ?? "")).join(","))];
  const link = document.createElement("a");
  link.href = URL.createObjectURL(new Blob([lines.join("\n")], { type: "text/csv" }));
  link.download = `${name}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}

/** Search, paging and CSV export for a table. Search matches any field of a row; export covers every matching row. */
export function useTable<T>(all: T[] | null, name: string): { rows: T[]; controls: ReactNode } {
  const [query, setQuery] = useState("");
  const [page, setPage] = useState(0);

  const needle = query.trim().toLowerCase();
  const matching = (all ?? []).filter((row) => !needle || JSON.stringify(row).toLowerCase().includes(needle));
  const pages = Math.max(1, Math.ceil(matching.length / PAGE_SIZE));
  const current = Math.min(page, pages - 1);

  const controls = (
    <div className="table-tools">
      <input
        type="search"
        aria-label={`Search ${name}`}
        placeholder="Search…"
        value={query}
        onChange={(e) => {
          setQuery(e.target.value);
          setPage(0);
        }}
      />
      <span>
        {matching.length} {matching.length === 1 ? "result" : "results"}
      </span>
      {pages > 1 && (
        <>
          <button className="ghost" disabled={current === 0} onClick={() => setPage(current - 1)}>
            Previous
          </button>
          <span>
            Page {current + 1} of {pages}
          </span>
          <button className="ghost" disabled={current === pages - 1} onClick={() => setPage(current + 1)}>
            Next
          </button>
        </>
      )}
      <button className="ghost" disabled={matching.length === 0} onClick={() => download(name, matching)}>
        Export CSV
      </button>
    </div>
  );

  return { rows: matching.slice(current * PAGE_SIZE, (current + 1) * PAGE_SIZE), controls };
}
