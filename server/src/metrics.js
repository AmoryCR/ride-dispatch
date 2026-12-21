// Request logging + latency percentiles per route.
// One JSON line per request goes to stdout -> Docker -> CloudWatch Logs.
// "country" comes from Cloudflare (CF-IPCountry) so latency can be compared by region.
const SAMPLES = 500;
const routes = new Map();

function record(route, ms) {
  let r = routes.get(route);
  if (!r) {
    r = { count: 0, errors: 0, samples: [] };
    routes.set(route, r);
  }
  r.count += 1;
  r.samples.push(ms);
  if (r.samples.length > SAMPLES) r.samples.shift();
  return r;
}

function percentile(sorted, p) {
  if (!sorted.length) return 0;
  const i = Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1);
  return sorted[Math.max(0, i)];
}

function middleware(region) {
  return (req, res, next) => {
    const start = process.hrtime.bigint();
    res.on('finish', () => {
      const ms = Number(process.hrtime.bigint() - start) / 1e6;
      const route = req.route ? `${req.method} ${req.route.path}` : `${req.method} unmatched`;
      const r = record(route, ms);
      if (res.statusCode >= 500) r.errors += 1;
      console.log(JSON.stringify({
        level: res.statusCode >= 500 ? 'error' : 'info',
        msg: 'request',
        route,
        status: res.statusCode,
        ms: Number(ms.toFixed(1)),
        region,
        country: req.get('cf-ipcountry') || '-',
        ray: req.get('cf-ray') || '-',
      }));
    });
    next();
  };
}

function snapshot() {
  const out = {};
  for (const [route, r] of routes) {
    const sorted = [...r.samples].sort((a, b) => a - b);
    out[route] = {
      count: r.count,
      errors: r.errors,
      p50_ms: Number(percentile(sorted, 50).toFixed(1)),
      p95_ms: Number(percentile(sorted, 95).toFixed(1)),
      p99_ms: Number(percentile(sorted, 99).toFixed(1)),
    };
  }
  return out;
}

module.exports = { middleware, snapshot, percentile };
