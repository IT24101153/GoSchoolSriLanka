import { useDeferredValue, useMemo, useState, type ReactNode } from "react";
import { plural } from "../format";
import { compare, searchText, toCsv } from "../table";
import { Icon } from "./Icon";
import { Empty, Loading } from "./ui";

export interface Column<T> {
  title: string;
  cell: (row: T) => ReactNode;
  /** The value to sort on. A column without one cannot be sorted. */
  by?: (row: T) => string | number;
  kind?: "number" | "actions";
}

const PAGE_SIZE = 25;

function download(name: string, rows: unknown[]) {
  const link = document.createElement("a");
  // Excel only reads Sinhala and Tamil names correctly when the file starts with this mark.
  link.href = URL.createObjectURL(new Blob(["\ufeff", toCsv(rows)], { type: "text/csv" }));
  link.download = `${name}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}

/**
 * A table with search, sorting, paging and CSV export. Search matches any value of a row; the export covers every match.
 * In a narrow space each row turns into a card. Define `columns` outside the component so they stay the same object.
 */
export function DataTable<T>({ name, rows, columns, id, empty }: {
  name: string;
  rows: T[] | null;
  columns: Column<T>[];
  id: (row: T) => number;
  empty: string;
}) {
  const [query, setQuery] = useState("");
  const [order, setOrder] = useState<{ column: Column<T>; down: boolean } | null>(null);
  const [page, setPage] = useState(0);

  const needle = useDeferredValue(query).trim().toLowerCase();
  const texts = useMemo(() => rows?.map(searchText) ?? [], [rows]);
  const found = useMemo(() => {
    const matching = (rows ?? []).filter((_, i) => texts[i].includes(needle));
    const by = order?.column.by;
    return by ? matching.sort((a, b) => compare(by(a), by(b)) * (order.down ? -1 : 1)) : matching;
  }, [rows, texts, needle, order]);

  const pages = Math.max(1, Math.ceil(found.length / PAGE_SIZE));
  const current = Math.min(page, pages - 1);
  const shown = found.slice(current * PAGE_SIZE, (current + 1) * PAGE_SIZE);

  function sort(column: Column<T>) {
    setOrder({ column, down: order?.column.title === column.title && !order.down });
    setPage(0);
  }

  const direction = order?.down ? "descending" : "ascending";

  return (
    <div className="card table-card">
      <div className="toolbar">
        <search>
          <Icon name="search" />
          <input
            type="search"
            aria-label={`Search ${name}`}
            placeholder={`Search ${name}`}
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setPage(0);
            }}
          />
        </search>
        <p className="muted" role="status">
          {rows && plural(found.length, "result")}
          {order && <span className="sr-only">{`, sorted by ${order.column.title}, ${direction}`}</span>}
        </p>
        <button type="button" className="button quiet small" disabled={found.length === 0} onClick={() => download(name, found)}>
          <Icon name="download" size={18} /> Export CSV
        </button>
      </div>

      {rows === null ? (
        <Loading />
      ) : found.length === 0 ? (
        <Empty>{rows.length === 0 ? empty : `Nothing matches "${query.trim()}".`}</Empty>
      ) : (
        <div className="table-space" tabIndex={0} role="region" aria-label={name}>
          <table>
            <thead>
              <tr>
                {columns.map((column) => (
                  <th
                    key={column.title}
                    scope="col"
                    className={column.kind}
                    aria-sort={order?.column.title === column.title ? direction : undefined}
                  >
                    {column.by ? (
                      <button type="button" aria-description="Sortable" onClick={() => sort(column)}>
                        {column.title}
                        <Icon name={order?.column.title === column.title ? "up" : "sort"} size={16} />
                      </button>
                    ) : (
                      <span className={column.kind === "actions" ? "sr-only" : undefined}>{column.title}</span>
                    )}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {shown.map((row) => (
                <tr key={id(row)}>
                  {columns.map((column, i) =>
                    i === 0 ? (
                      <th key={column.title} scope="row">
                        {column.cell(row)}
                      </th>
                    ) : (
                      <td key={column.title} className={column.kind} data-label={column.title}>
                        {column.cell(row)}
                      </td>
                    ),
                  )}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {pages > 1 && (
        <nav className="pager" aria-label="Pages">
          <button type="button" className="button quiet small" disabled={current === 0} onClick={() => setPage(current - 1)}>
            Previous
          </button>
          <span>
            Page {current + 1} of {pages}
          </span>
          <button type="button" className="button quiet small" disabled={current === pages - 1} onClick={() => setPage(current + 1)}>
            Next
          </button>
        </nav>
      )}
    </div>
  );
}
