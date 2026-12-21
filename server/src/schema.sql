-- Ride-hailing prototype schema (PostgreSQL). Safe to run more than once.
CREATE TABLE IF NOT EXISTS trips (
  id                  UUID PRIMARY KEY,
  rider_id            TEXT NOT NULL,
  driver_id           TEXT NOT NULL,
  rider_phone_masked  TEXT NOT NULL,
  driver_phone_masked TEXT NOT NULL,
  pickup_lng          DOUBLE PRECISION NOT NULL,
  pickup_lat          DOUBLE PRECISION NOT NULL,
  dropoff_lng         DOUBLE PRECISION NOT NULL,
  dropoff_lat         DOUBLE PRECISION NOT NULL,
  distance_km         NUMERIC(8,2) NOT NULL,
  duration_min        INTEGER NOT NULL,
  surge               NUMERIC(3,1) NOT NULL,
  fare_egp            INTEGER NOT NULL,
  route_source        TEXT NOT NULL,
  status              TEXT NOT NULL DEFAULT 'assigned',
  requested_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  completed_at        TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS payments (
  id           BIGSERIAL PRIMARY KEY,
  trip_id      UUID NOT NULL UNIQUE REFERENCES trips(id),
  amount_egp   INTEGER NOT NULL,
  status       TEXT NOT NULL,
  provider_ref TEXT NOT NULL,
  charged_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS receipts (
  id         BIGSERIAL PRIMARY KEY,
  trip_id    UUID NOT NULL UNIQUE REFERENCES trips(id),
  receipt_no TEXT NOT NULL,
  body       JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS trips_status_idx ON trips (status, requested_at DESC);
