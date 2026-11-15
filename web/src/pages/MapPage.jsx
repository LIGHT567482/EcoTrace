import { lazy, Suspense, useEffect, useMemo, useRef, useState } from "react";
import { useSearchParams } from "react-router-dom";
import { api } from "../api";
import { haversineKm, KANSANGA, isWithinKansanga } from "../utils/geo";
import {
  getDirectRouteGuide,
  getShortestRoadRoute,
} from "../utils/routing";

const DropOffMap = lazy(() => import("../components/DropOffMap"));

function getCurrentLocation() {
  return new Promise((resolve, reject) => {
    if (!navigator.geolocation) {
      reject(new Error("Location services are not available in this browser."));
      return;
    }
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => resolve({ lat: coords.latitude, lng: coords.longitude }),
      (error) => {
        const message =
          error.code === error.PERMISSION_DENIED
            ? "Allow location access to get directions from your current position."
            : "Could not determine your current location. Check location services and try again.";
        reject(new Error(message));
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 30000 },
    );
  });
}

function formatDistance(meters) {
  return meters < 1000
    ? `${Math.round(meters)} m`
    : `${(meters / 1000).toFixed(1)} km`;
}

export default function MapPage() {
  const [points, setPoints] = useState([]);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(true);
  const [gettingRoute, setGettingRoute] = useState(false);
  const [origin, setOrigin] = useState(null);
  const [route, setRoute] = useState(null);
  const [params, setParams] = useSearchParams();
  const autoRouted = useRef(false);

  useEffect(() => {
    let active = true;
    api("/dropoff-points/?page_size=100")
      .then((data) => {
        const locations = (data.results || data).filter(
          (point) =>
            point.is_active &&
            point.town?.trim().toLowerCase() === "kansanga" &&
            point.latitude != null &&
            point.longitude != null &&
            isWithinKansanga({
              lat: point.latitude,
              lng: point.longitude,
            }),
        );
        if (active) setPoints(locations);
      })
      .catch((loadError) => {
        if (active) setError(loadError.message);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);

  const selectedId = params.get("id");
  const selected = useMemo(
    () => points.find((point) => String(point.id) === String(selectedId)) || null,
    [points, selectedId],
  );

  function select(id) {
    if (gettingRoute) return;
    autoRouted.current = false;
    setParams(id == null ? {} : { id: String(id) });
    setOrigin(null);
    setRoute(null);
    setError("");
  }

  async function getDirections(target = selected) {
    if (!target) {
      setError("Select a Kansanga drop-off point first.");
      return;
    }
    setError("");
    setOrigin(null);
    setRoute(null);
    setGettingRoute(true);
    try {
      const currentPosition = await getCurrentLocation();
      const destination = {
        lat: target.latitude,
        lng: target.longitude,
      };
      let directions;
      let notice = "";
      try {
        directions = await getShortestRoadRoute(currentPosition, destination);
      } catch {
        directions = getDirectRouteGuide(currentPosition, destination);
        notice =
          "Road routing is temporarily unavailable, so EcoTrace is guiding you with a direct in-app route. The map and steps below still stay inside EcoTrace.";
      }
      setOrigin(currentPosition);
      setRoute({ ...directions, notice });
    } catch (routeError) {
      setError(routeError.message);
    } finally {
      setGettingRoute(false);
    }
  }

  function routeFromStation(id) {
    const point = points.find((item) => String(item.id) === String(id));
    if (!point) return;
    autoRouted.current = true;
    setParams({ id: String(id), directions: "1" });
    getDirections(point);
  }

  useEffect(() => {
    if (loading || !selected || params.get("directions") !== "1") return;
    if (autoRouted.current) return;
    autoRouted.current = true;
    getDirections(selected);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [loading, selected, params]);

  return (
    <div className="map-page">
      <div className="page-head">
        <div>
          <h1>Kansanga drop-off map</h1>
          <p>
            The shaded 2.5 km area is the Kansanga service zone. Every station
            keeps its registered fixed position. Select one, then get the
            shortest road route and turn-by-turn directions from where you are -
            all inside EcoTrace.
          </p>
        </div>
        <div className="actions">
          <span className="status">Kansanga only</span>
        </div>
      </div>
      {error && <div className="alert error">{error}</div>}
      <div className="map-layout">
        <div>
          <div className="map-frame card">
            {loading ? (
              <div className="empty">Loading Kansanga stations…</div>
            ) : (
              <Suspense fallback={<div className="empty">Loading map…</div>}>
                <DropOffMap
                  points={points}
                  selected={selected}
                  origin={origin}
                  route={route}
                  onSelect={select}
                  onDirections={routeFromStation}
                />
              </Suspense>
            )}
          </div>
          {selected && (
            <section className="card directions">
              <div className="directions-head">
                <strong>Directions to {selected.name}</strong>
                <span className="sub">
                  {selected.address} · {selected.town}
                  {selected.opening_hours && ` · ${selected.opening_hours}`}
                </span>
                <span className="sub station-fixed-note">
                  Fixed station position: {Number(selected.latitude).toFixed(5)},{" "}
                  {Number(selected.longitude).toFixed(5)}
                </span>
              </div>
              <button
                className="btn"
                onClick={() => getDirections(selected)}
                disabled={gettingRoute}
              >
                {gettingRoute
                  ? "Finding the shortest route…"
                  : route
                    ? "Refresh directions from my location"
                    : "Get directions from my location"}
              </button>
              <p className="sub">
                EcoTrace asks for your current location and calculates the
                shortest road route in this screen. Your map never opens an
                external map app.
              </p>
              {route && (
                <>
                  {route.notice && <div className="alert info">{route.notice}</div>}
                  <p className="sub">
                    {route.direct
                      ? "Direct in-app guidance"
                      : "Shortest available road route"}{" "}
                    · {formatDistance(route.distance)} · about{" "}
                    {Math.max(1, Math.round(route.duration / 60))} min
                  </p>
                  <ol className="route-steps">
                    {route.steps.map((step, index) => (
                      <li key={`${index}-${step}`}>{step}</li>
                    ))}
                  </ol>
                </>
              )}
            </section>
          )}
        </div>
        <aside className="map-list">
          <div className="card map-list-head">
            <strong>Fixed Kansanga drop-off points</strong>
            <small className="muted">
              {points.length} active station{points.length === 1 ? "" : "s"}
              {" · "}
              tap one and request directions
            </small>
          </div>
          {points.map((point) => {
            const active = String(point.id) === String(selectedId);
            const distance = origin
              ? haversineKm(origin, {
                  lat: point.latitude,
                  lng: point.longitude,
                })
              : null;
            return (
              <article
                key={point.id}
                className={`map-pin card ${active ? "active" : ""}`}
              >
                <button
                  type="button"
                  className="map-pin-main"
                  onClick={() => select(point.id)}
                  disabled={gettingRoute}
                >
                  <strong>{point.name}</strong>
                  <span className="sub">{point.address}</span>
                  <span className="sub">
                    {point.opening_hours || "Hours not listed"}
                    {distance != null &&
                      ` · ${distance < 1 ? `${Math.round(distance * 1000)} m` : `${distance.toFixed(1)} km`} from you`}
                  </span>
                </button>
                <button
                  type="button"
                  className="btn ghost small map-pin-route"
                  onClick={() => routeFromStation(point.id)}
                  disabled={gettingRoute}
                >
                  {gettingRoute && active ? "Routing…" : "Directions"}
                </button>
              </article>
            );
          })}
          {!points.length && !loading && !error && (
            <div className="empty">
              No active, fixed Kansanga drop-off points listed yet. Add one in
              Manage drop-off points (within 2.5 km of Kansanga centre at{" "}
              {KANSANGA.lat.toFixed(4)}, {KANSANGA.lng.toFixed(4)}).
            </div>
          )}
        </aside>
      </div>
    </div>
  );
}
