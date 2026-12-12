import { Link, useParams } from "react-router-dom";
import { useFetch } from "../api/useFetch";
import { apiOrigin } from "../api/client";
import { AccountActions } from "../components/actions";
import { Icon } from "../components/Icon";
import { Badge, Loading, Meter, PaidUntil, Page, Phone, Photos, Plate, Problem, Stars, Stops } from "../components/ui";
import { day, money, plural } from "../format";
import type { DriverDetail } from "../types";

export default function DriverDetailPage() {
  const { id } = useParams();
  const { data: d, error, reload } = useFetch<DriverDetail>(`/admin/drivers/${id}`);

  const back = (
    <Link className="back" to="/drivers">
      <Icon name="back" /> All drivers
    </Link>
  );
  if (!d) {
    return (
      <>
        {back}
        <Page title="Driver">
          <Problem error={error} retry={reload} />
          {!error && <Loading />}
        </Page>
      </>
    );
  }

  const average = d.reviews.reduce((sum, r) => sum + r.rating, 0) / d.reviews.length;

  return (
    <>
      {back}
      <Page
        title={d.fullName}
        lead={
          <span className="facts">
            <Badge status={d.status} />
            <span>
              <Icon name="call" size={18} /> <Phone number={d.phoneNumber} whatsApp={d.whatsApp} />
            </span>
            <span>
              <Icon name="mail" size={18} /> <a href={`mailto:${d.email}`}>{d.email}</a>
            </span>
            <span>Joined {day(d.createdAt)}</span>
          </span>
        }
        actions={<AccountActions user={d} />}
      >
        <Problem error={error} retry={reload} />
        <div className="detail">
          <div>
            <section className="card">
              <h2>Vehicle</h2>
              {d.vehicle ? (
                <>
                  <p className="facts">
                    <Plate number={d.vehicle.registrationNumber} />
                    <Badge status={d.vehicle.approvalStatus === "Active" ? "Approved" : d.vehicle.approvalStatus} />
                  </p>
                  <p>
                    {d.acceptedSeats} of {plural(d.vehicle.capacity, "seat")} taken
                  </p>
                  <Meter value={d.acceptedSeats} max={d.vehicle.capacity} label="Seats taken" />
                  <Photos urls={d.vehicle.photoUrls} of={d.vehicle.registrationNumber} />
                </>
              ) : (
                <p className="muted">No vehicle.</p>
              )}
            </section>

            <section className="card">
              <h2>Bank account</h2>
              {d.bank.bankAccountNumber ? (
                <p>
                  <strong>{d.bank.bankAccountNumber}</strong>
                  <br />
                  {[d.bank.bankName, d.bank.bankBranch].filter(Boolean).join(", ")}
                </p>
              ) : (
                <p className="muted">Not added yet.</p>
              )}
            </section>

            <section className="card">
              <h2>
                Ratings {d.reviews.length > 0 && <Stars rating={Number(average.toFixed(1))} />}
              </h2>
              {d.reviews.length === 0 && <p className="muted">No ratings yet.</p>}
              <ul className="list">
                {d.reviews.map((r) => (
                  <li key={r.id}>
                    <div>
                      <strong>{r.parent}</strong>
                      {r.comment && <p>{r.comment}</p>}
                      <small>{day(r.createdAt)}</small>
                    </div>
                    <Stars rating={r.rating} />
                  </li>
                ))}
              </ul>
            </section>
          </div>

          <div>
            <section className="card">
              <h2>Routes</h2>
              {d.routes.length === 0 && <p className="muted">No routes yet.</p>}
              {d.routes.map((r) => (
                <div key={r.id} className="route">
                  <h3>{r.name}</h3>
                  <p className="muted">
                    {r.pricingType === "Daily" ? `${money(r.pricePerDay)} for each day ridden` : `${money(r.pricePerMonth)} a month`}
                  </p>
                  <Stops stops={r.stops} />
                </div>
              ))}
            </section>

            <section className="card">
              <h2>Subscription</h2>
              <p className="facts">
                <Badge status={d.subscriptions.state.status} />
                <PaidUntil state={d.subscriptions.state} />
              </p>
              {d.subscriptions.payments.length === 0 && <p className="muted">No payment yet.</p>}
              <ul className="list">
                {d.subscriptions.payments.map((p) => (
                  <li key={p.id}>
                    <div>
                      <strong>{money(p.amount)}</strong>
                      <small>
                        {p.coversFrom && p.coversTo
                          ? `${day(p.coversFrom)} to ${day(p.coversTo)}, ${p.method === "Cash" ? "cash" : "bank transfer"}`
                          : `Receipt sent ${day(p.submittedAt)}`}
                      </small>
                    </div>
                    <div className="buttons">
                      {p.invoiceUrl ? (
                        <a className="button quiet small" href={apiOrigin + p.invoiceUrl} target="_blank" rel="noreferrer">
                          Invoice
                        </a>
                      ) : (
                        <Badge status="Waiting" />
                      )}
                    </div>
                  </li>
                ))}
              </ul>
              <Link className="button quiet" to="/subscriptions">
                See subscriptions
              </Link>
            </section>
          </div>
        </div>
      </Page>
    </>
  );
}
