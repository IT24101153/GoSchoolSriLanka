import { useState } from "react";
import { Link } from "react-router-dom";
import { useFetch } from "../api/useFetch";
import { Icon } from "../components/Icon";
import { Badge, Empty, Loading, Page, Problem, Stops } from "../components/ui";
import { money } from "../format";
import { searchText } from "../table";
import type { RouteRow } from "../types";

export default function RoutesPage() {
  const { data, error, reload } = useFetch<RouteRow[]>("/admin/routes");
  const [query, setQuery] = useState("");
  const found = data?.filter((row) => searchText(row).includes(query.trim().toLowerCase()));

  return (
    <Page
      title="Routes"
      lead="Where each van goes, and what a seat costs."
      actions={
        <search>
          <Icon name="search" />
          <input type="search" aria-label="Search routes" placeholder="Search a school, stop or driver" value={query} onChange={(e) => setQuery(e.target.value)} />
        </search>
      }
    >
      <Problem error={error} retry={reload} />
      {!found ? (
        <Loading />
      ) : found.length === 0 ? (
        <Empty icon="route">{data?.length ? `Nothing matches "${query.trim()}".` : "No routes yet. Drivers add them in the app."}</Empty>
      ) : (
        <div className="tiles">
          {found.map(({ driver, route }) => (
            <article key={route.id} className="card">
              <h2>{route.name}</h2>
              <div className="facts">
                <Link to={`/drivers/${driver.id}`}>{driver.fullName}</Link>
                <Badge status={driver.status} />
              </div>
              <p>
                <strong>{money(route.pricePerMonth)}</strong> a month, {money(route.pricePerDay)} a day
              </p>
              <Stops stops={route.stops} />
            </article>
          ))}
        </div>
      )}
    </Page>
  );
}
