// Phone masking: riders and drivers never see each other's real number,
// and the real number is never stored or logged.
function maskPhone(phone) {
  const s = String(phone || '').replace(/[^\d+]/g, '');
  if (s.length < 7) return '*'.repeat(s.length);
  const head = s.slice(0, 5);
  const tail = s.slice(-2);
  return head + '*'.repeat(s.length - 7) + tail;
}

// Deterministic mock number for a simulated driver.
function mockDriverPhone(driverId) {
  let h = 0;
  for (const c of String(driverId)) h = (h * 31 + c.charCodeAt(0)) % 100000000;
  return '+2010' + String(h).padStart(8, '0');
}

module.exports = { maskPhone, mockDriverPhone };
