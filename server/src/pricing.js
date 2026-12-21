// Fare estimate + zone-based surge multiplier (pure functions, easy to test).
const BASE_EGP = 15;
const PER_KM_EGP = 6;
const PER_MIN_EGP = 1;
const MIN_FARE_EGP = 25;
const MAX_SURGE = 3;

// ~2 km grid cell used as the surge zone.
function zoneId(point) {
  const cell = 0.02;
  return `${Math.floor(point.lng / cell)}:${Math.floor(point.lat / cell)}`;
}

// demand = ride requests in the zone (last 5 min), supply = free drivers nearby.
function surgeMultiplier(demand, supply) {
  if (demand <= 0) return 1;
  if (supply <= 0) return MAX_SURGE;
  const ratio = demand / supply;
  if (ratio <= 1) return 1;
  const surge = 1 + 0.5 * (ratio - 1);
  return Math.min(MAX_SURGE, Math.round(surge * 10) / 10);
}

function fareEstimate(distanceKm, durationMin, surge = 1) {
  const raw = (BASE_EGP + PER_KM_EGP * distanceKm + PER_MIN_EGP * durationMin) * surge;
  return Math.max(MIN_FARE_EGP, Math.round(raw));
}

module.exports = { zoneId, surgeMultiplier, fareEstimate, MAX_SURGE, MIN_FARE_EGP };
