-- =====================================================================
-- HARAKA RIDES | 04_schema.sql
-- Phase 3: the clean, normalised model.
--
--   fleet schema   (owned by the fleet system)
--     vehicles          one row per real car: the ONE canonical copy
--     fuel_logs         one row per fill-up
--     maintenance_logs  one row per service event
--
--   booking schema (owned by the bookings system)
--     customers         one row per rider
--     drivers           one row per driver
--     trips             one row per trip, pointing at a customer, a
--                       driver and (across schemas) a vehicle
--
-- Design decisions
-- * Vehicles live in `fleet`: the fleet system is the source of truth
--   for what a car is (make, model, year, type, status). The bookings
--   export only repeats the plate, make and model; those copies are
--   dropped and trips keep just a vehicle_id.
-- * The reconciliation key is the normalised plate number
--   (UPPER(TRIM(plate))). It is UNIQUE in fleet.vehicles and is used
--   once, at load time, to look up vehicle_id for every trip and log.
-- * Surrogate keys (GENERATED ... AS IDENTITY) for customers, drivers
--   and vehicles: names and phones can change, an id never does.
--   trip_id and log_id are kept from the source systems because they
--   are already unique after de-duplication and the business uses them.
-- * booking.trips.vehicle_id is a cross-schema foreign key to
--   fleet.vehicles, so a trip can never point at a car that does not
--   exist.
-- =====================================================================

DROP SCHEMA IF EXISTS booking CASCADE;
DROP SCHEMA IF EXISTS fleet   CASCADE;

CREATE SCHEMA fleet;
CREATE SCHEMA booking;


-- =====================================================================
-- FLEET
-- =====================================================================

CREATE TABLE fleet.vehicles (
    vehicle_id    INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    plate_number  TEXT     NOT NULL UNIQUE,         -- reconciliation key
    make          TEXT     NOT NULL,
    model         TEXT     NOT NULL,
    model_year    SMALLINT CHECK (model_year BETWEEN 1990 AND 2030),
    vehicle_type  TEXT,
    status        TEXT     NOT NULL CHECK (status IN ('Active', 'Under Repair', 'Retired'))
);

CREATE TABLE fleet.fuel_logs (
    fuel_log_id   INT PRIMARY KEY,                  -- source log_id
    vehicle_id    INT           NOT NULL REFERENCES fleet.vehicles (vehicle_id),
    fill_date     DATE          NOT NULL,
    liters        NUMERIC(6,2)  NOT NULL CHECK (liters > 0),
    fuel_cost_kes NUMERIC(10,2) NOT NULL CHECK (fuel_cost_kes >= 0),
    odometer_km   INT           CHECK (odometer_km >= 0),
    station_name  TEXT
);

CREATE TABLE fleet.maintenance_logs (
    maintenance_log_id   INT PRIMARY KEY,           -- source log_id
    vehicle_id           INT           NOT NULL REFERENCES fleet.vehicles (vehicle_id),
    service_date         DATE          NOT NULL,
    service_type         TEXT          NOT NULL,
    maintenance_cost_kes NUMERIC(10,2) NOT NULL CHECK (maintenance_cost_kes >= 0),
    mechanic_name        TEXT,
    next_service_due     DATE
);


-- =====================================================================
-- BOOKING
-- =====================================================================

CREATE TABLE booking.customers (
    customer_id  INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name    TEXT NOT NULL,
    phone        TEXT UNIQUE,                       -- +254XXXXXXXXX
    home_area    TEXT
);

CREATE TABLE booking.drivers (
    driver_id    INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name    TEXT NOT NULL,
    phone        TEXT UNIQUE
);

CREATE TABLE booking.trips (
    trip_id          INT PRIMARY KEY,               -- source trip_id
    customer_id      INT NOT NULL REFERENCES booking.customers (customer_id),
    driver_id        INT NOT NULL REFERENCES booking.drivers (driver_id),
    vehicle_id       INT NOT NULL REFERENCES fleet.vehicles (vehicle_id),  -- cross-schema FK
    trip_date        DATE NOT NULL,
    pickup_time      TIME,
    pickup_area      TEXT,
    dropoff_area     TEXT,
    distance_km      NUMERIC(5,1)  CHECK (distance_km >= 0),
    payment_method   TEXT NOT NULL CHECK (payment_method IN ('Cash', 'Card', 'M-Pesa')),
    status           TEXT NOT NULL CHECK (status IN ('Completed', 'Cancelled', 'No-Show')),
    fare_kes         NUMERIC(10,2) NOT NULL CHECK (fare_kes >= 0),
    customer_rating  SMALLINT      CHECK (customer_rating BETWEEN 1 AND 5)
);

-- Indexes on foreign keys used by the analysis joins.
CREATE INDEX ON booking.trips (customer_id);
CREATE INDEX ON booking.trips (driver_id);
CREATE INDEX ON booking.trips (vehicle_id);
CREATE INDEX ON fleet.fuel_logs (vehicle_id);
CREATE INDEX ON fleet.maintenance_logs (vehicle_id);
