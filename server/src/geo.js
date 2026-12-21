// Geospatial matching on Redis GEO indexes (GEOADD / GEOSEARCH).
const GEO_KEY = 'drivers:geo';
const SEEN_KEY = 'drivers:seen';
const BUSY_KEY = 'drivers:busy';

function validPoint(p) {
  return (
    p &&
    Number.isFinite(p.lng) &&
    Number.isFinite(p.lat) &&
    p.lng >= -180 &&
    p.lng <= 180 &&
    p.lat >= -85 &&
    p.lat <= 85
  );
}

// Great-circle distance in km.
function haversineKm(a, b) {
  const R = 6371;
  const rad = (d) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

async function updateDriver(redis, id, point, now = Date.now()) {
  if (await redis.sismember(BUSY_KEY, id)) return { id, status: 'busy' };
  await redis
    .multi()
    .geoadd(GEO_KEY, point.lng, point.lat, id)
    .zadd(SEEN_KEY, now, id)
    .exec();
  return { id, status: 'available' };
}

async function nearbyDrivers(redis, point, radiusKm, count = 10) {
  const rows = await redis.call(
    'GEOSEARCH', GEO_KEY,
    'FROMLONLAT', point.lng, point.lat,
    'BYRADIUS', radiusKm, 'km',
    'ASC', 'COUNT', count,
    'WITHCOORD', 'WITHDIST'
  );
  return rows.map(([id, dist, [lng, lat]]) => ({
    id,
    distance_km: Number(Number(dist).toFixed(2)),
    lng: Number(lng),
    lat: Number(lat),
  }));
}

// Drop drivers that stopped reporting.
async function pruneStale(redis, ttlMs, now = Date.now()) {
  const stale = await redis.zrangebyscore(SEEN_KEY, 0, now - ttlMs);
  if (stale.length) {
    await redis.multi().zrem(GEO_KEY, ...stale).zrem(SEEN_KEY, ...stale).exec();
  }
  return stale.length;
}

async function markBusy(redis, id) {
  await redis.multi().sadd(BUSY_KEY, id).zrem(GEO_KEY, id).zrem(SEEN_KEY, id).exec();
}

async function markFree(redis, id) {
  await redis.srem(BUSY_KEY, id);
}

async function onlineCount(redis) {
  return redis.zcard(GEO_KEY);
}

module.exports = {
  validPoint, haversineKm, updateDriver, nearbyDrivers,
  pruneStale, markBusy, markFree, onlineCount, BUSY_KEY,
};
