// Mock fleet: N drivers wander around central Cairo and report every 4 s,
// exactly like real driver phones would.
const config = require('./config');
const geo = require('./geo');

const CENTER = { lng: 31.2757, lat: 30.0544 };

function start(redis, count) {
  const drivers = Array.from({ length: count }, (_, i) => ({
    id: `drv-${String(i + 1).padStart(3, '0')}`,
    lng: CENTER.lng + (Math.random() - 0.5) * 0.16,
    lat: CENTER.lat + (Math.random() - 0.5) * 0.14,
  }));

  async function tick() {
    try {
      for (const d of drivers) {
        d.lng += (Math.random() - 0.5) * 0.003;
        d.lat += (Math.random() - 0.5) * 0.003;
        d.lng = Math.min(Math.max(d.lng, CENTER.lng - 0.1), CENTER.lng + 0.1);
        d.lat = Math.min(Math.max(d.lat, CENTER.lat - 0.09), CENTER.lat + 0.09);
        await geo.updateDriver(redis, d.id, d);
      }
      await geo.pruneStale(redis, config.driverTtlMs);
    } catch (err) {
      console.error(JSON.stringify({ level: 'warn', msg: 'simulator tick failed', err: err.message }));
    }
  }

  tick();
  const timer = setInterval(tick, config.driverUpdateMs);
  timer.unref();
  return () => clearInterval(timer);
}

module.exports = { start };
