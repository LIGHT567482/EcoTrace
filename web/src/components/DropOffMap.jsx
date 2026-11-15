import { useEffect } from "react";
import {
  Circle,
  CircleMarker,
  LayersControl,
  MapContainer,
  Polyline,
  Popup,
  TileLayer,
  Tooltip,
  useMap,
} from "react-leaflet";
import "leaflet/dist/leaflet.css";
import { KANSANGA, KANSANGA_RADIUS_KM } from "../utils/geo";

function MapViewport({ selected, origin, route }) {
  const map = useMap();
  const selectedLatitude = selected?.latitude;
  const selectedLongitude = selected?.longitude;
  const originLatitude = origin?.lat;
  const originLongitude = origin?.lng;
  const routeCoordinates = route?.coordinates;

  useEffect(() => {
    if (routeCoordinates?.length && !route?.direct) {
      map.fitBounds(routeCoordinates, { padding: [32, 32] });
      return;
    }
    if (routeCoordinates?.length && originLatitude != null) {
      map.fitBounds(
        [
          [originLatitude, originLongitude],
          [routeCoordinates[routeCoordinates.length - 1][0], routeCoordinates[routeCoordinates.length - 1][1]],
        ],
        { padding: [40, 40] },
      );
      return;
    }
    if (selectedLatitude != null && selectedLongitude != null) {
      map.setView([selectedLatitude, selectedLongitude], 16);
    } else if (originLatitude != null && originLongitude != null) {
      map.setView([originLatitude, originLongitude], 15);
    } else {
      map.setView([KANSANGA.lat, KANSANGA.lng], 13);
    }
  }, [
    map,
    originLatitude,
    originLongitude,
    routeCoordinates,
    route?.direct,
    selectedLatitude,
    selectedLongitude,
  ]);
  return null;
}

export default function DropOffMap({
  points,
  selected,
  origin,
  route,
  onSelect,
  onDirections,
}) {
  return (
    <MapContainer
      center={[KANSANGA.lat, KANSANGA.lng]}
      zoom={13}
      scrollWheelZoom
      className="dropoff-map-canvas"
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
      <MapViewport selected={selected} origin={origin} route={route} />
      <Circle
        center={[KANSANGA.lat, KANSANGA.lng]}
        radius={KANSANGA_RADIUS_KM * 1000}
        pathOptions={{
          color: "#128a52",
          weight: 2,
          dashArray: "7 6",
          fillColor: "#128a52",
          fillOpacity: 0.1,
        }}
      >
        <Tooltip permanent direction="center" className="kansanga-area-label">
          Kansanga · 2.5 km service area
        </Tooltip>
      </Circle>
      {points.map((point) => {
        const isSelected = String(point.id) === String(selected?.id);
        return (
          <CircleMarker
            key={point.id}
            center={[point.latitude, point.longitude]}
            radius={isSelected ? 11 : 7}
            pathOptions={{
              color: "#075e3b",
              weight: isSelected ? 3 : 1.5,
              fillColor: isSelected ? "#f2a71b" : "#128a52",
              fillOpacity: 1,
            }}
            eventHandlers={{ click: () => onSelect(point.id) }}
          >
            <Tooltip>{point.name}</Tooltip>
            <Popup>
              <strong>{point.name}</strong>
              <br />
              {point.address}
              <br />
              {point.opening_hours || "Hours not listed"}
              {point.phone && (
                <>
                  <br />
                  {point.phone}
                </>
              )}
              {onDirections && (
                <>
                  <br />
                  <button
                    type="button"
                    className="btn small"
                    style={{ marginTop: "0.4rem" }}
                    onClick={() => onDirections(point.id)}
                  >
                    Directions from my location
                  </button>
                </>
              )}
            </Popup>
          </CircleMarker>
        );
      })}
      {origin && (
        <CircleMarker
          center={[origin.lat, origin.lng]}
          radius={8}
          pathOptions={{
            color: "#1f4e79",
            fillColor: "#2f80ed",
            fillOpacity: 1,
          }}
        >
          <Tooltip permanent direction="top">You are here</Tooltip>
        </CircleMarker>
      )}
      {route && (
        <Polyline
          positions={route.coordinates}
          pathOptions={{
            color: route.direct ? "#b26a00" : "#1268a8",
            weight: 5,
            opacity: 0.9,
            dashArray: route.direct ? "10 8" : undefined,
          }}
        />
      )}
    </MapContainer>
  );
}
