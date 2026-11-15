import { directionsSteps, haversineKm } from "./geo";

function formatDistance(meters) {
  return meters < 1000
    ? `${Math.round(meters)} m`
    : `${(meters / 1000).toFixed(1)} km`;
}

function describeStep(step) {
  const maneuver = step.maneuver || {};
  const road = step.name ? ` onto ${step.name}` : "";
  let action;
  if (maneuver.type === "depart") {
    action = `Head ${maneuver.modifier || "straight"}${road}`;
  } else if (maneuver.type === "arrive") {
    action = "Arrive at the drop-off point";
  } else if (maneuver.type === "roundabout" || maneuver.type === "rotary") {
    action = `At the roundabout, take exit ${maneuver.exit || ""}${road}`.trim();
  } else {
    action = `${maneuver.type || "Continue"}${
      maneuver.modifier ? ` ${maneuver.modifier}` : ""
    }${road}`;
  }
  const instruction = action.charAt(0).toUpperCase() + action.slice(1);
  return `${instruction} · ${formatDistance(step.distance)}`;
}

export function getDirectRouteGuide(origin, destination) {
  const km = haversineKm(origin, destination);
  return {
    distance: km * 1000,
    duration: (km / 18) * 3600,
    coordinates: [
      [origin.lat, origin.lng],
      [destination.lat, destination.lng],
    ],
    steps: directionsSteps(origin, destination).steps,
    direct: true,
  };
}

export async function getShortestRoadRoute(origin, destination) {
  const coordinates = [
    `${origin.lng},${origin.lat}`,
    `${destination.lng},${destination.lat}`,
  ].join(";");
  const params = new URLSearchParams({
    alternatives: "3",
    steps: "true",
    overview: "full",
    geometries: "geojson",
  });
  const response = await fetch(
    `https://router.project-osrm.org/route/v1/driving/${coordinates}?${params}`,
    { signal: AbortSignal.timeout(20000) },
  );
  if (!response.ok) {
    throw new Error(`Routing service failed (${response.status}). Try again.`);
  }
  const result = await response.json();
  if (result.code !== "Ok" || !result.routes?.length) {
    throw new Error("No road route found between your location and this station.");
  }

  const shortest = result.routes.reduce((best, route) =>
    route.distance < best.distance ? route : best,
  );
  const steps = shortest.legs.flatMap((leg) => leg.steps).map(describeStep);
  return {
    distance: shortest.distance,
    duration: shortest.duration,
    coordinates: shortest.geometry.coordinates.map(([longitude, latitude]) => [
      latitude,
      longitude,
    ]),
    steps,
  };
}
