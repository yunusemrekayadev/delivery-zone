CREATE EXTENSION IF NOT EXISTS postgis;

CREATE TABLE IF NOT EXISTS delivery_vehicle (
  id text PRIMARY KEY CHECK (id ~ '^[a-z][a-z0-9-]{1,31}$'),
  label text NOT NULL CHECK (length(label) BETWEEN 1 AND 60),
  latest_sequence integer CHECK (latest_sequence > 0)
);

CREATE TABLE IF NOT EXISTS delivery_zone (
  id text PRIMARY KEY CHECK (id ~ '^[a-z][a-z0-9-]{1,31}$'),
  label text NOT NULL CHECK (length(label) BETWEEN 1 AND 60),
  area geometry(Polygon,4326) NOT NULL,
  CHECK (ST_IsValid(area) AND NOT ST_IsEmpty(area))
);
CREATE INDEX IF NOT EXISTS delivery_zone_area_gist ON delivery_zone USING GIST(area);

CREATE TABLE IF NOT EXISTS delivery_fix (
  vehicle_id text REFERENCES delivery_vehicle(id),
  sequence integer CHECK (sequence > 0),
  observed_at timestamptz NOT NULL,
  position geometry(Point,4326) NOT NULL,
  zone_ids text[] NOT NULL,
  PRIMARY KEY(vehicle_id, sequence)
);

CREATE TABLE IF NOT EXISTS delivery_crossing (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  vehicle_id text NOT NULL,
  sequence integer NOT NULL,
  zone_id text NOT NULL REFERENCES delivery_zone(id),
  direction text NOT NULL CHECK (direction IN ('enter','exit')),
  observed_at timestamptz NOT NULL,
  UNIQUE(vehicle_id, sequence, zone_id),
  FOREIGN KEY (vehicle_id,sequence) REFERENCES delivery_fix(vehicle_id,sequence)
);
