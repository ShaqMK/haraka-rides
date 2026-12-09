-- =====================================================================
-- HARAKA RIDES | 01_staging.sql
-- Phase 1: load both raw CSV exports as-is.
--
-- Rule: every staging column is TEXT. Nothing has been verified yet,
-- so nothing is cast on the way IN. Casting happens on the way OUT
-- (see 05_load_clean_tables.sql). A row can never fail to load.
--
-- Run from the repository root:  psql -d haraka -f sql/01_staging.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- Where does staging live?
-- In its own schema, separate from the clean `booking` and `fleet`
-- schemas. Raw data and modelled data have different rules (TEXT vs.
-- typed, no keys vs. keys), different users and different lifetimes:
-- staging can be truncated and reloaded at any time without touching
-- a single clean table.
-- ---------------------------------------------------------------------
DROP SCHEMA IF EXISTS staging CASCADE;
CREATE SCHEMA staging;

SET search_path TO staging;

-- ---------------------------------------------------------------------
-- Fleet export: one row per fuel fill-up OR maintenance event.
-- ---------------------------------------------------------------------
CREATE TABLE fleet_staging (
    log_id            TEXT,
    vehicle_plate     TEXT,
    vehicle_make      TEXT,
    vehicle_model     TEXT,
    vehicle_year      TEXT,
    vehicle_type      TEXT,
    vehicle_status    TEXT,
    event_type        TEXT,
    event_date        TEXT,
    liters            TEXT,
    fuel_cost         TEXT,
    odometer_reading  TEXT,
    station_name      TEXT,
    service_type      TEXT,
    maintenance_cost  TEXT,
    mechanic_name     TEXT,
    next_service_due  TEXT
);

-- ---------------------------------------------------------------------
-- Bookings export: one row per trip, denormalised (customer, driver
-- and vehicle details repeat on every row).
-- ---------------------------------------------------------------------
CREATE TABLE trips_staging (
    trip_id          TEXT,
    customer_name    TEXT,
    customer_phone   TEXT,
    customer_area    TEXT,
    driver_name      TEXT,
    driver_phone     TEXT,
    vehicle_plate    TEXT,
    vehicle_make     TEXT,
    vehicle_model    TEXT,
    pickup_area      TEXT,
    dropoff_area     TEXT,
    trip_date        TEXT,
    pickup_time      TEXT,
    distance_km      TEXT,
    payment_method   TEXT,
    status           TEXT,
    fare_amount      TEXT,
    customer_rating  TEXT
);

-- ---------------------------------------------------------------------
-- Load the CSVs (psql client-side copy, header row skipped).
-- Empty cells arrive as NULL.
-- ---------------------------------------------------------------------
\copy staging.fleet_staging FROM 'data/raw/fleet.csv' WITH (FORMAT csv, HEADER true)
\copy staging.trips_staging FROM 'data/raw/trips.csv' WITH (FORMAT csv, HEADER true)

-- Check the load: expect 106 fleet rows and 406 trip rows.
SELECT 'fleet_staging' AS table_name, COUNT(*) AS row_count FROM staging.fleet_staging
UNION ALL
SELECT 'trips_staging', COUNT(*) FROM staging.trips_staging;
