import { lazy, Suspense, useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api } from "../api";
import { useAuth } from "../auth";
import { isWithinKansanga } from "../utils/geo";

const MapCoordinatePicker = lazy(
  () => import("../components/MapCoordinatePicker"),
);

const EMPTY_FORM = {
  name: "",
  address: "",
  town: "Kansanga",
  latitude: "",
  longitude: "",
  phone: "",
  opening_hours: "",
  is_active: true,
};

function errorMessage(error) {
  if (error.data && typeof error.data === "object") {
    return Object.values(error.data).flat().join(" ");
  }
  return error.message;
}

export default function DropOffsPage() {
  const { user } = useAuth();
  const isAdmin = user?.role === "ADMIN";
  const [points, setPoints] = useState([]);
  const [search, setSearch] = useState("");
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");
  const [busyPoint, setBusyPoint] = useState(null);
  const [form, setForm] = useState(EMPTY_FORM);
  const [editingId, setEditingId] = useState(null);

  async function load() {
    try {
      const data = await api("/dropoff-points/?page_size=100");
      setPoints(data.results || data);
      setError("");
    } catch (loadError) {
      setError(loadError.message);
    }
  }

  useEffect(() => {
    let active = true;
    api("/dropoff-points/?page_size=100")
      .then((data) => {
        if (active) setPoints(data.results || data);
      })
      .catch((loadError) => {
        if (active) setError(loadError.message);
      });
    return () => {
      active = false;
    };
  }, []);

  function edit(point) {
    setEditingId(point.id);
    setForm({
      name: point.name,
      address: point.address,
      town: "Kansanga",
      latitude: point.latitude ?? "",
      longitude: point.longitude ?? "",
      phone: point.phone || "",
      opening_hours: point.opening_hours || "",
      is_active: point.is_active,
    });
    setError("");
    setSuccess("");
  }

  function cancelEdit() {
    setEditingId(null);
    setForm(EMPTY_FORM);
    setError("");
  }

  async function savePoint(event) {
    event.preventDefault();
    setError("");
    setSuccess("");
    const latitude = Number(form.latitude);
    const longitude = Number(form.longitude);
    if (
      form.town.trim().toLowerCase() !== "kansanga" ||
      !isWithinKansanga({ lat: latitude, lng: longitude })
    ) {
      setError("Drop-off points can only be added within the Kansanga area.");
      return;
    }
    setBusyPoint("form");
    const body = {
      ...form,
      name: form.name.trim(),
      address: form.address.trim(),
      town: "Kansanga",
      latitude,
      longitude,
      phone: form.phone.trim(),
      opening_hours: form.opening_hours.trim(),
    };
    try {
      await api(
        editingId ? `/dropoff-points/${editingId}/` : "/dropoff-points/",
        { method: editingId ? "PATCH" : "POST", body },
      );
      setSuccess(editingId ? "Drop-off point updated." : "Drop-off point added.");
      setEditingId(null);
      setForm(EMPTY_FORM);
      await load();
    } catch (saveError) {
      setError(errorMessage(saveError));
    } finally {
      setBusyPoint(null);
    }
  }

  async function toggleActive(point) {
    setError("");
    setSuccess("");
    setBusyPoint(point.id);
    try {
      await api(`/dropoff-points/${point.id}/`, {
        method: "PATCH",
        body: { is_active: !point.is_active },
      });
      setSuccess(
        `${point.name} ${point.is_active ? "deactivated" : "activated"}.`,
      );
      await load();
    } catch (toggleError) {
      setError(toggleError.message);
    } finally {
      setBusyPoint(null);
    }
  }

  async function deletePoint(point) {
    const confirmed = window.confirm(
      `Delete ${point.name} permanently?\n\n` +
        "It will be removed from every map and station list. Past collection " +
        "requests keep their history without a linked station.",
    );
    if (!confirmed) return;
    setError("");
    setSuccess("");
    setBusyPoint(point.id);
    try {
      await api(`/dropoff-points/${point.id}/`, { method: "DELETE" });
      setSuccess(`${point.name} deleted.`);
      if (String(editingId) === String(point.id)) {
        setEditingId(null);
        setForm(EMPTY_FORM);
      }
      await load();
    } catch (deleteError) {
      setError(errorMessage(deleteError));
    } finally {
      setBusyPoint(null);
    }
  }

  async function notifyRecyclers(point) {    setError("");
    setSuccess("");
    setBusyPoint(point.id);
    try {
      const result = await api(`/dropoff-points/${point.id}/capacity-alert/`, {
        method: "POST",
        body: {},
      });
      setSuccess(`${result.notified} recycler${result.notified === 1 ? "" : "s"} notified.`);
    } catch (notifyError) {
      setError(notifyError.message);
    } finally {
      setBusyPoint(null);
    }
  }

  const filteredPoints = points.filter((point) =>
    [point.name, point.address, point.town, point.phone]
      .join(" ")
      .toLowerCase()
      .includes(search.trim().toLowerCase()),
  );
  const selectedPosition =
    form.latitude !== "" &&
    form.longitude !== "" &&
    isWithinKansanga({
      lat: Number(form.latitude),
      lng: Number(form.longitude),
    })
      ? { lat: Number(form.latitude), lng: Number(form.longitude) }
      : null;

  return (
    <div>
      <div className="page-head">
        <div>
          <h1>{isAdmin ? "Manage drop-off points" : "Drop-off points"}</h1>
          <p>
            {isAdmin
              ? "Add, update, and activate certified collection stations. Coordinates place each station on the map."
              : "Certified locations where you can hand over e-waste yourself."}
          </p>
        </div>
        <Link className="btn ghost" to="/map">View map</Link>
      </div>
      {error && <div className="alert error">{error}</div>}
      {success && <div className="alert success">{success}</div>}

      {isAdmin && (
        <section className="card" style={{ marginBottom: "1rem" }}>
          <h2>{editingId ? "Update drop-off point" : "Add drop-off point"}</h2>
          <form className="form row" onSubmit={savePoint}>
            <label className="field">
              Station name
              <input
                value={form.name}
                onChange={(event) => setForm({ ...form, name: event.target.value })}
                required
                maxLength={150}
              />
            </label>
            <label className="field">
              Town
              <input
                value={form.town}
                readOnly
                aria-readonly="true"
              />
            </label>
            <label className="field">
              Address
              <input
                value={form.address}
                onChange={(event) => setForm({ ...form, address: event.target.value })}
                required
                maxLength={255}
              />
            </label>
            <div className="field station-location-picker">
              <span>Station position</span>
              {editingId != null &&
                form.latitude !== "" &&
                form.longitude !== "" &&
                !selectedPosition && (
                  <div className="alert error">
                    This saved station is outside Kansanga. Select a new
                    location inside the shaded area before saving.
                  </div>
                )}
              <Suspense fallback={<div className="empty">Loading map…</div>}>
                <MapCoordinatePicker
                  position={selectedPosition}
                  onSelect={({ lat, lng }) =>
                    setForm((current) => ({
                      ...current,
                      latitude: lat.toFixed(7),
                      longitude: lng.toFixed(7),
                    }))
                  }
                />
              </Suspense>
            </div>
            <label className="field">
              Latitude
              <input
                type="number"
                min="-90"
                max="90"
                step="any"
                value={form.latitude}
                readOnly
                required
              />
            </label>
            <label className="field">
              Longitude
              <input
                type="number"
                min="-180"
                max="180"
                step="any"
                value={form.longitude}
                readOnly
                required
              />
            </label>
            <label className="field">
              Phone
              <input
                value={form.phone}
                onChange={(event) => setForm({ ...form, phone: event.target.value })}
                maxLength={30}
              />
            </label>
            <label className="field">
              Opening hours
              <input
                value={form.opening_hours}
                onChange={(event) =>
                  setForm({ ...form, opening_hours: event.target.value })
                }
                maxLength={200}
              />
            </label>
            <label className="field">
              <span>Active</span>
              <input
                type="checkbox"
                checked={form.is_active}
                onChange={(event) =>
                  setForm({ ...form, is_active: event.target.checked })
                }
              />
            </label>
            <div className="actions">
              <button
                className="btn"
                disabled={
                  busyPoint === "form" ||
                  !form.name.trim() ||
                  !form.address.trim() ||
                  form.latitude === "" ||
                  form.longitude === "" ||
                  !isWithinKansanga({
                    lat: Number(form.latitude),
                    lng: Number(form.longitude),
                  })
                }
              >
                {busyPoint === "form"
                  ? "Saving…"
                  : editingId
                    ? "Save changes"
                    : "Add station"}
              </button>
              {editingId && (
                <button className="btn ghost" type="button" onClick={cancelEdit}>
                  Cancel
                </button>
              )}
            </div>
          </form>
        </section>
      )}

      <label className="field" style={{ marginBottom: "1rem" }}>
        Search drop-off points
        <input
          type="search"
          value={search}
          onChange={(event) => setSearch(event.target.value)}
          placeholder="Name, town, address, or phone"
        />
      </label>
      <div className="grid cols-2">
        {filteredPoints.map((point) => (
          <article
            className="card"
            key={point.id}
            style={{ opacity: point.is_active ? 1 : 0.6 }}
          >
            <h3>{point.name}</h3>
            <strong>{point.town}</strong>
            <p className="sub">
              {point.address}
              <br />
              Hours: {point.opening_hours || "-"}
              <br />
              Phone: {point.phone || "-"}
              {point.latitude != null && point.longitude != null && (
                <>
                  <br />
                  Fixed position: {Number(point.latitude).toFixed(5)},{" "}
                  {Number(point.longitude).toFixed(5)}
                </>
              )}
            </p>
            <span className="status">
              {point.is_active ? "Active station" : "Inactive"}
            </span>
            <div className="actions">
              {point.is_active &&
                point.latitude != null &&
                point.longitude != null &&
                point.town?.trim().toLowerCase() === "kansanga" &&
                isWithinKansanga({
                  lat: point.latitude,
                  lng: point.longitude,
                }) && (
                <>
                  <Link className="btn ghost small" to={`/map?id=${point.id}`}>
                    View on Kansanga map
                  </Link>
                  <Link
                    className="btn small"
                    to={`/map?id=${point.id}&directions=1`}
                  >
                    Directions from my location
                  </Link>
                </>
              )}
              {isAdmin && (
                <>
                  <button className="btn ghost small" onClick={() => edit(point)}>
                    Edit
                  </button>
                  <button
                    className="btn ghost small"
                    disabled={busyPoint === point.id}
                    onClick={() => toggleActive(point)}
                  >
                    {point.is_active ? "Deactivate" : "Activate"}
                  </button>
                  <button
                    className="btn danger small"
                    disabled={busyPoint === point.id}
                    onClick={() => deletePoint(point)}
                  >
                    {busyPoint === point.id ? "Deleting…" : "Delete"}
                  </button>
                </>
              )}
              {user?.role === "COLLECTOR" &&
                (point.town || "").toLowerCase() ===
                  (user.town || "").toLowerCase() && (
                  <button
                    className="btn small"
                    disabled={busyPoint === point.id}
                    onClick={() => notifyRecyclers(point)}
                  >
                    {busyPoint === point.id ? "Sending…" : "Notify recyclers: full"}
                  </button>
                )}
            </div>
          </article>
        ))}
        {!filteredPoints.length && !error && (
          <div className="empty">
            {points.length
              ? "No matching drop-off points."
              : "No drop-off points listed yet."}
          </div>
        )}
      </div>
    </div>
  );
}
