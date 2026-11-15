import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api } from "../api";
import { isWithinKansanga } from "../utils/geo";

export default function DropOffPointsSection({
  title = "Drop-off points",
  description = "Certified locations where you can hand over e-waste.",
}) {
  const [points, setPoints] = useState([]);
  const [error, setError] = useState("");

  useEffect(() => {
    let active = true;
    api("/dropoff-points/?page_size=100")
      .then((data) => {
        if (active) {
          setPoints((data.results || data).filter((point) => point.is_active));
        }
      })
      .catch((loadError) => {
        if (active) setError(loadError.message);
      });
    return () => {
      active = false;
    };
  }, []);

  return (
    <section className="card mt">
      <div className="page-head">
        <div>
          <h2>{title}</h2>
          <p>
            {description}
            {points.length > 0 &&
              ` · ${points.length} active location${points.length === 1 ? "" : "s"}`}
          </p>
        </div>
        <div className="actions">
          <Link className="btn ghost small" to="/dropoffs">
            All locations
          </Link>
          <Link className="btn small" to="/map">
            Open map
          </Link>
        </div>
      </div>
      {error && <div className="alert error">{error}</div>}
      {!error && !points.length && (
        <div className="empty">No active drop-off points listed yet.</div>
      )}
      {!!points.length && (
        <div className="grid cols-2">
          {points.map((point) => (
            <article className="card" key={point.id}>
              <strong>{point.name}</strong>
              <p className="sub">
                {point.address} · {point.town}
                <br />
                Hours: {point.opening_hours || "Not listed"}
                {point.phone && (
                  <>
                    <br />
                    Phone: {point.phone}
                  </>
                )}
              </p>
              {point.latitude != null &&
              point.longitude != null &&
              point.town?.trim().toLowerCase() === "kansanga" &&
              isWithinKansanga({
                lat: point.latitude,
                lng: point.longitude,
              }) ? (
                <div className="actions">
                  <Link className="btn ghost small" to={`/map?id=${point.id}`}>
                    View on Kansanga map
                  </Link>
                  <Link
                    className="btn small"
                    to={`/map?id=${point.id}&directions=1`}
                  >
                    Directions
                  </Link>
                </div>
              ) : point.town?.trim().toLowerCase() !== "kansanga" ||
                !isWithinKansanga({
                  lat: point.latitude,
                  lng: point.longitude,
                }) ? (
                <span className="sub">Outside Kansanga map coverage</span>
              ) : (
                <span className="sub">Position not available</span>
              )}
            </article>
          ))}
        </div>
      )}
    </section>
  );
}
