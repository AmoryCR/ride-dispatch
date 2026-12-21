// PostgreSQL access. Every query is parameterised (no string-built SQL).
const fs = require('fs');
const path = require('path');
const { Pool } = require('pg');
const config = require('./config');

const pool = new Pool({ ...config.pg, max: 10, connectionTimeoutMillis: 3000 });
pool.on('error', (err) => console.error(JSON.stringify({ level: 'error', msg: 'pg pool error', err: err.message })));

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Wait for the database and create tables if they are missing.
async function init(retries = 30) {
  const sql = fs.readFileSync(path.join(__dirname, 'schema.sql'), 'utf8');
  for (let i = 1; ; i += 1) {
    try {
      await pool.query(sql);
      return;
    } catch (err) {
      if (i >= retries) throw err;
      console.log(JSON.stringify({ level: 'warn', msg: 'db not ready, retrying', attempt: i, err: err.message }));
      await sleep(2000);
    }
  }
}

async function ping() {
  await pool.query('SELECT 1');
  return true;
}

async function createTrip(t) {
  await pool.query(
    `INSERT INTO trips (id, rider_id, driver_id, rider_phone_masked, driver_phone_masked,
       pickup_lng, pickup_lat, dropoff_lng, dropoff_lat,
       distance_km, duration_min, surge, fare_egp, route_source)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14)`,
    [t.id, t.rider_id, t.driver_id, t.rider_phone_masked, t.driver_phone_masked,
      t.pickup.lng, t.pickup.lat, t.dropoff.lng, t.dropoff.lat,
      t.distance_km, t.duration_min, t.surge, t.fare_egp, t.route_source]
  );
}

async function getTrip(id) {
  const { rows } = await pool.query(
    `SELECT t.*, p.status AS payment_status
       FROM trips t LEFT JOIN payments p ON p.trip_id = t.id
      WHERE t.id = $1`, [id]
  );
  return rows[0] || null;
}

// Returns the trip only if it moved from 'assigned' to 'completed' now.
async function completeTrip(id) {
  const { rows } = await pool.query(
    `UPDATE trips SET status = 'completed', completed_at = now()
      WHERE id = $1 AND status = 'assigned' RETURNING *`, [id]
  );
  return rows[0] || null;
}

// Idempotent: a retried job never charges or prints a receipt twice.
async function recordPayment({ tripId, amount, providerRef, receiptNo, body }) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await client.query(
      `INSERT INTO payments (trip_id, amount_egp, status, provider_ref)
       VALUES ($1,$2,'captured',$3) ON CONFLICT (trip_id) DO NOTHING`,
      [tripId, amount, providerRef]
    );
    await client.query(
      `INSERT INTO receipts (trip_id, receipt_no, body)
       VALUES ($1,$2,$3) ON CONFLICT (trip_id) DO NOTHING`,
      [tripId, receiptNo, JSON.stringify(body)]
    );
    await client.query(`UPDATE trips SET status = 'paid' WHERE id = $1`, [tripId]);
    await client.query('COMMIT');
  } catch (err) {
    await client.query('ROLLBACK');
    throw err;
  } finally {
    client.release();
  }
}

async function getReceipt(tripId) {
  const { rows } = await pool.query(
    'SELECT receipt_no, body, created_at FROM receipts WHERE trip_id = $1', [tripId]
  );
  return rows[0] || null;
}

async function tripStats() {
  const { rows } = await pool.query(
    `SELECT count(*)::int AS total,
            count(*) FILTER (WHERE status = 'assigned')::int  AS in_progress,
            count(*) FILTER (WHERE status = 'completed')::int AS awaiting_payment,
            count(*) FILTER (WHERE status = 'paid')::int      AS paid,
            coalesce(sum(fare_egp) FILTER (WHERE status = 'paid'), 0)::int AS revenue_egp
       FROM trips WHERE requested_at > now() - interval '24 hours'`
  );
  return rows[0];
}

module.exports = {
  init, ping, createTrip, getTrip, completeTrip, recordPayment, getReceipt, tripStats,
  close: () => pool.end(),
};
