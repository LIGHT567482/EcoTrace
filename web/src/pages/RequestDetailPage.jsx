import { useCallback, useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, formatDate, formatUGX } from "../api";
import { useAuth } from "../auth";
import { isWithinKansanga } from "../utils/geo";

export default function RequestDetailPage() {
  const { id } = useParams();
  const { user } = useAuth();
  const [req, setReq] = useState(null);
  const [error, setError] = useState("");
  const [note, setNote] = useState("");
  const [verificationCode, setVerificationCode] = useState("");
  const [measuredWeight, setMeasuredWeight] = useState("");

  const load = useCallback(() => {
    api(`/requests/${id}/`)
      .then(setReq)
      .catch((e) => setError(e.message));
  }, [id]);

  useEffect(load, [load]);

  async function act(path, body) {
    const confirmations = {
      cancel: "Cancel this request? This cannot be undone.",
      reject: "Reject this consignment? Nothing will be credited for it.",
      release: "Release this pickup? The assignment will be removed.",
    };
    if (confirmations[path] && !window.confirm(confirmations[path])) return;
    setError("");
    try {
      await api(`/requests/${id}/${path}/`, { method: "POST", body: body || {} });
      setVerificationCode("");
      load();
    } catch (e) {
      setError(e.message);
    }
  }

  if (!req) return <div>{error ? <div className="alert error">{error}</div> : "Loading…"}</div>;

  const isCollector = user.role === "COLLECTOR";
  const isRecycler = user.role === "RECYCLER" || user.role === "ADMIN";
  const isOwner = req.consumer_detail?.id === user.id;
  return (
    <div>
      <div className="page-head">
        <div>
          <h1>{req.reference}</h1>
          <p>
            {req.request_type} · <span className={`status ${req.status}`}>{req.status_label}</span>{" "}
            · created {formatDate(req.created_at)}
          </p>
        </div>
        <Link className="btn ghost" to="/requests">
          Back to list
        </Link>
      </div>
      {error && <div className="alert error">{error}</div>}

      <div className="grid cols-2">
        <div className="card">
          <h3>Items</h3>
          {req.items.map((it) => (
            <div className="item-row" key={it.id} style={{ marginBottom: "0.5rem" }}>
              <div>
                <strong>{it.type_name}</strong>
                {it.hazardous && (
                  <span className="status REJECTED" style={{ marginLeft: "0.5rem" }}>
                    Hazardous
                  </span>
                )}
                <br />
                <small>
                  {it.category_name} · qty {it.quantity} · {it.condition} ·{" "}
                  {Number(it.points ?? 0).toLocaleString()} base points
                </small>
              </div>
              <div className="right">
                <small>{Number(it.points ?? 0).toLocaleString()} base points</small>
              </div>
            </div>
          ))}
        </div>

        <div className="card">
          <h3>Details</h3>
          <p className="sub">
            Consumer: <strong>{req.consumer_detail?.full_name || req.consumer_detail?.phone}</strong>
            <br />
            Collector: {req.collector_name || "unassigned"}
            {req.request_type === "PICKUP" && (
              <>
                <br />
                Pickup proof: {req.pickup_confirmed ? "confirmed by consumer" : "not yet confirmed"}
                {req.pickup_confirmed_at && <> · {formatDate(req.pickup_confirmed_at)}</>}
              </>
            )}
            <br />
            {req.request_type === "PICKUP" ? (
              `Pickup address: ${req.pickup_address || "-"}`
            ) : (
              <>
                Drop-off point: {req.dropoff_point_detail?.name || "-"}
                {req.dropoff_point_detail?.id != null &&
                  req.dropoff_point_detail.latitude != null &&
                  req.dropoff_point_detail.longitude != null &&
                  isWithinKansanga({
                    lat: req.dropoff_point_detail.latitude,
                    lng: req.dropoff_point_detail.longitude,
                  }) && (
                    <>
                      {" · "}
                      <Link
                        to={`/map?id=${req.dropoff_point_detail.id}&directions=1`}
                      >
                        Directions
                      </Link>
                    </>
                  )}
              </>
            )}
            <br />
            Preferred date: {req.preferred_date || "-"}
            <br />
            E-waste collected:{" "}
            <strong>
              {req.measured_weight_kg == null
                ? "Not yet measured"
                : `${Number(req.measured_weight_kg).toFixed(2)} kg`}
            </strong>
            <br />
            Estimated reward under the current policy:{" "}
            <strong>{formatUGX(req.reward_ugx)}</strong>
            {Number(req.hazardous_count ?? 0) > 0 && (
              <>
                <br />
                Hazardous units: <strong>{req.hazardous_count}</strong> (specialised
                handling)
              </>
            )}
            <br />
            {req.consumer_note && <>Note: {req.consumer_note}</>}
          </p>
          {req.reward_credited && (
            <div className="alert success">
              {req.points_earned.toLocaleString()} points credited to the consumer wallet.
            </div>
          )}
          {req.certificate && (
            <div className="alert success">
              Certificate <strong>{req.certificate.code}</strong> ·{" "}
              {req.certificate.summary} ·{" "}
              {Number(req.certificate.measured_weight_kg ?? 0).toFixed(2)} kg e-waste collected
            </div>
          )}
          {req.processing && (
            <p className="sub">
              Processing: {req.processing.method} · received {req.processing.items_received}/
              {req.processing.items_expected} items at {formatDate(req.processing.processed_at)}
            </p>
          )}
        </div>
      </div>

      <div className="card mt">
        <h3>Status timeline</h3>
        <ul className="timeline">
          {req.events.map((e) => (
            <li key={e.id}>
              <strong>{e.status_label || e.status}</strong>
              {e.note && <> - {e.note}</>}
              <small>
                {formatDate(e.created_at)}
                {e.actor_name ? ` · ${e.actor_name}` : ""}
              </small>
            </li>
          ))}
        </ul>
      </div>

      <div className="card mt">
        <h3>Actions</h3>
        <div className="actions">
          {isOwner && ["PENDING", "ASSIGNED"].includes(req.status) && (
            <button className="btn danger" onClick={() => act("cancel")}>
              Cancel request
            </button>
          )}
          {isCollector && req.status === "PENDING" && (
            <button className="btn" onClick={() => act("claim")}>
              Claim pickup
            </button>
          )}
          {isOwner && req.request_type === "PICKUP" && req.status === "ASSIGNED" && (
            <p className="sub">
              After weighing your e-waste, the collector sends a confirmation code
              and the measured weight to your notifications. Share the code at handoff.
            </p>
          )}
          {isCollector &&
            ["ASSIGNED", "COLLECTED"].includes(req.status) &&
            req.events?.some(
              (e) => e.status === "ASSIGNED" && e.actor_name === (user.full_name || user.phone)
            ) && (
              <>
                {req.status === "ASSIGNED" && (
                  <>
                    {req.measured_weight_kg == null ? (
                      <>
                        <label className="field">
                          Measured e-waste weight (kg)
                          <input
                            type="number"
                            inputMode="decimal"
                            min="0.01"
                            step="0.01"
                            value={measuredWeight}
                            onChange={(event) => setMeasuredWeight(event.target.value)}
                            required
                          />
                        </label>
                        <button
                          className="btn"
                          disabled={!measuredWeight || Number(measuredWeight) <= 0}
                          onClick={() => act("measure", { measured_weight_kg: measuredWeight })}
                        >
                          {req.request_type === "PICKUP"
                            ? "Record weight & send code"
                            : "Record weight & mark collected"}
                        </button>
                      </>
                    ) : req.request_type === "PICKUP" ? (
                      <>
                        <p className="sub">
                          {Number(req.measured_weight_kg).toFixed(2)} kg recorded.
                          The confirmation code was sent to the consumer with this weight.
                        </p>
                        <label className="field">
                          Consumer confirmation code
                          <input
                            type="text"
                            inputMode="numeric"
                            pattern="[0-9]{8}"
                            maxLength={8}
                            value={verificationCode}
                            onChange={(event) => setVerificationCode(event.target.value.replace(/\D/g, "").slice(0, 8))}
                            required
                          />
                        </label>
                        <button
                          className="btn"
                          disabled={!req.pickup_confirmation_sent || verificationCode.length !== 8}
                          onClick={() => act("transition", { status: "COLLECTED", note, verification_code: verificationCode })}
                        >
                          Verify handoff
                        </button>
                      </>
                    ) : (
                      <p className="sub">
                        {Number(req.measured_weight_kg).toFixed(2)} kg recorded.
                      </p>
                    )}
                    <button className="btn ghost" onClick={() => act("release")}>
                      Release
                    </button>
                  </>
                )}
                {req.status === "COLLECTED" && (
                  <button className="btn" onClick={() => act("transition", { status: "IN_TRANSIT", note })}>
                    Send to facility
                  </button>
                )}
              </>
            )}
          {isRecycler && req.status === "IN_TRANSIT" && (
            <button
              className="btn"
              onClick={() =>
                act("receive", {
                  items_received: req.item_count,
                  method: "RECYCLING",
                  notes: note,
                })
              }
            >
              Record receipt
            </button>
          )}
          {isRecycler && req.status === "RECEIVED" && (
            <>
              <button className="btn" onClick={() => act("process", { method: "RECYCLING", notes: note })}>
                Verify disposal & credit reward
              </button>
              <button
                className="btn danger"
                onClick={() => act("reject", { reason: note || "Rejected at facility" })}
              >
                Reject
              </button>
            </>
          )}
        </div>
        {(isCollector || isRecycler) && (
          <label className="field mt">
            Note / reason (optional)
            <input value={note} onChange={(e) => setNote(e.target.value)} />
          </label>
        )}
        {!isOwner && !isCollector && !isRecycler && (
          <p className="muted">No actions available for your role.</p>
        )}
      </div>
    </div>
  );
}
