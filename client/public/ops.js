// Operations dashboard: reads /api/admin/stats every 4 s.
(function () {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const set = (id, v) => { $(id).textContent = String(v); };

  async function load() {
    try {
      const res = await fetch('/api/admin/stats');
      if (!res.ok) throw new Error('Stats unavailable (' + res.status + ')');
      const s = await res.json();
      set('o-region', s.region);
      set('o-version', s.version);
      set('s-available', s.drivers.available);
      set('s-ontrip', s.drivers.on_trip);
      set('s-trips', s.trips_24h.total);
      set('s-paid', s.trips_24h.paid);
      set('s-revenue', s.trips_24h.revenue_egp);
      set('s-queue', s.payment_queue.waiting);
      set('s-dead', s.payment_queue.dead_letter);
      set('b-state', s.map_api.state + (s.map_api.forced_failure ? ' (outage simulated)' : ''));
      set('b-calls', s.map_api.calls);
      set('b-failures', s.map_api.failures);
      set('b-fallbacks', s.map_api.fallbacks);
      const rows = $('l-rows');
      rows.replaceChildren();
      Object.keys(s.latency).sort().forEach((route) => {
        const r = s.latency[route];
        const tr = document.createElement('tr');
        [route, r.count, r.p50_ms, r.p95_ms].forEach((v, i) => {
          const td = document.createElement('td');
          td.textContent = String(v);
          if (i > 0) td.className = 'num';
          tr.appendChild(td);
        });
        rows.appendChild(tr);
      });
      set('o-msg', '');
    } catch (e) {
      set('o-msg', e.message);
    }
  }

  async function chaos(fail) {
    await fetch('/api/admin/chaos/maps', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ fail: fail }),
    });
    load();
  }

  $('btn-fail').addEventListener('click', () => chaos(true));
  $('btn-heal').addEventListener('click', () => chaos(false));
  load();
  setInterval(load, 4000);
})();
