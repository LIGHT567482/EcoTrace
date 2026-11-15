import { useEffect, useState } from "react";
import {
  Circle,
  CircleMarker,
  LayersControl,
  MapContainer,
  TileLayer,
  Tooltip,
  useMap,
  useMapEvents,
} from "react-leaflet";
import "leaflet/dist/leaflet.css";
import {
  KANSANGA,
  KANSANGA_RADIUS_KM,
  isWithinKansanga,
} from "../utils/geo";

function CoordinateEvents({ onSelect }) {
  useMapEvents({
    click(event) {
      onSelect(event.latlng);
    },
    contextmenu(event) {
      onSelect(event.latlng);
    },
  });
  return null;
}

function Recenter({ position }) {
  const map = useMap();
  const latitude = position?.lat;
  const longitude = position?.lng;
  useEffect(() => {
    if (latitude != null && longitude != null) {
      map.setView([latitude, longitude], map.getZoom());
    }
  }, [latitude, longitude, map]);
  return null;
}

export default function MapCoordinatePicker({ position, onSelect }) {
  const center = position || KANSANGA;
  const [message, setMessage] = useState("");

  function choosePosition(point) {
    if (!isWithinKansanga(point)) {
      setMessage("Stations can only be placed within the Kansanga area.");
      return;
    }
    setMessage("");
    onSelect(point);
  }

  return (
    <div>
      <p className="sub">
        Click or long-press inside the shaded Kansanga area to set the station
        location.
      </p>
      {message && <div className="alert error">{message}</div>}
      <div className="station-location-map">
        <MapContainer
          center={center}
          zoom={position ? 17 : 13}
          scrollWheelZoom
          className="station-location-map-canvas"
        >
          <LayersControl position="topright">
            <LayersControl.BaseLayer checked name="Street map">
              <TileLayer
                attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
                url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
              />
            </LayersControl.BaseLayer>
            <LayersControl.BaseLayer name="Satellite (houses)">
              <TileLayer
                attribution="Tiles &copy; Esri &mdash; Source: Esri, Maxar, Earthstar Geographics, and the GIS User Community"
                url="https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"
                maxZoom={19}
                maxNativeZoom={19}
              />
            </LayersControl.BaseLayer>
          </LayersControl>
          <CoordinateEvents onSelect={choosePosition} />
          <Recenter position={position} />
          <Circle
            center={[KANSANGA.lat, KANSANGA.lng]}
            radius={KANSANGA_RADIUS_KM * 1000}
            pathOptions={{
              color: "#128a52",
              weight: 2,
              dashArray: "7 6",
              fillColor: "#128a52",
              fillOpacity: 0.12,
            }}
          >
            <Tooltip permanent direction="center" className="kansanga-area-label">
              Kansanga · 2.5 km station area
            </Tooltip>
          </Circle>
          {position && (
            <CircleMarker
              center={position}
              radius={9}
              pathOptions={{ color: "#b42318", fillColor: "#e5484d", fillOpacity: 1 }}
            />
          )}
        </MapContainer>
      </div>
    </div>
  );
}
