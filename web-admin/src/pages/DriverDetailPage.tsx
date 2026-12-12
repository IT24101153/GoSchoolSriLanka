import { Link, useParams } from "react-router-dom";
import { useFetch } from "../api/useFetch";
import { AccountActions, MarkPaid } from "../components/actions";
import { Icon } from "../components/Icon";
import { Badge, Loading, Meter, Page, Phone, Photos, Plate, Problem, Stars, Stops } from "../components/ui";
import { day, money, monthName, plural } from "../format";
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
              <Icon name="call" size={18} /> <Phone number={d.phoneNumber} />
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
                    {money(r.pricePerMonth)} a month, {money(r.pricePerDay)} a day
                  </p>
                  <Stops stops={r.stops} />
                </div>
              ))}
            </section>

            <section className="card">
              <h2>Subscriptions</h2>
              {d.subscriptions.length === 0 && <p className="muted">Not billed yet.</p>}
              <ul className="list">
                {d.subscriptions.map((s) => (
                  <li key={s.id}>
                    <div>
                      <strong>{monthName(s.billingYear, s.billingMonth)}</strong>
                      <small>
                        {money(s.amount)}
                        {s.paidAt && `, paid ${day(s.paidAt)}`}
                      </small>
                    </div>
                    <div className="buttons">
                      <Badge status={s.status === "Pending" ? "Unpaid" : s.status} />
                      <MarkPaid subscription={s} driver={d.fullName} />
                    </div>
                  </li>
                ))}
              </ul>
            </section>
          </div>
        </div>
      </Page>
    </>
  );
}
