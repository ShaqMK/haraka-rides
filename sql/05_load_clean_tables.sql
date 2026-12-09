-- =====================================================================
-- HARAKA RIDES | 05_load_clean_tables.sql
-- Phase 4 (part 2): move data out of staging into the clean model.
-- This is where TEXT becomes typed data and where business rules are
-- applied. Order matters: vehicles -> people -> trips -> logs.
-- =====================================================================


-- =====================================================================
-- 1. VEHICLES (fleet.vehicles) - built first, everything points here
-- =====================================================================
-- Plates are already UPPER(TRIM())-ed in both staging tables, so
-- 'kda496f' and ' KDA496F ' are now the same car. Profiling showed one
-- set of attributes per plate, so DISTINCT returns exactly one row each.
INSERT INTO fleet.vehicles (plate_number, make, model, model_year, vehicle_type, status)
SELECT DISTINCT
    vehicle_plate,
    vehicle_make,
    vehicle_model,
    vehicle_year::SMALLINT,
    vehicle_type,
    vehicle_status
FROM staging.fleet_staging
ORDER BY vehicle_plate;

-- Every plate in the bookings export must exist in the fleet register.
-- Fail loudly rather than silently dropping trips later.
DO $$
DECLARE
    unknown_plates TEXT;
BEGIN
    SELECT STRING_AGG(DISTINCT t.vehicle_plate, ', ')
    INTO unknown_plates
    FROM staging.trips_staging AS t
    LEFT JOIN fleet.vehicles   AS v ON v.plate_number = t.vehicle_plate
    WHERE v.vehicle_id IS NULL;

    IF unknown_plates IS NOT NULL THEN
        RAISE EXCEPTION 'Trip plates missing from fleet register: %', unknown_plates;
    END IF;
END $$;


-- =====================================================================
-- 2. CUSTOMERS (booking.customers)
-- =====================================================================
-- What makes two rows the same person? Normalised name + phone.
-- Profiling showed each customer name has exactly ONE phone number
-- wherever a phone is present, so rows with a missing phone can be
-- matched on name and still get the right number (MAX ignores NULLs).
-- home_area: the most frequent non-blank area recorded for that person
-- (some rows have it blank).
INSERT INTO booking.customers (full_name, phone, home_area)
SELECT
    customer_name,
    MAX(customer_phone)                                       AS phone,
    MODE() WITHIN GROUP (ORDER BY customer_area)              AS home_area
FROM staging.trips_staging
GROUP BY customer_name
ORDER BY customer_name;

-- Note: 'Brian Otieno' and 'Hassan Wafula' appear as both a customer
-- and a driver, with different phone numbers. They are different
-- people, which is why customers and drivers are kept in separate tables.


-- =====================================================================
-- 3. DRIVERS (booking.drivers)
-- =====================================================================
INSERT INTO booking.drivers (full_name, phone)
SELECT
    driver_name,
    MAX(driver_phone) AS phone
FROM staging.trips_staging
GROUP BY driver_name
ORDER BY driver_name;


-- =====================================================================
-- 4. TRIPS (booking.trips)
-- =====================================================================
-- Business rules applied here:
-- * distance_km < 0: the pricing rule (fare = 100 + 45 x km) matches
--   every negative-distance trip exactly when the sign is dropped, so
--   the minus is a typo. ABS() keeps the trip and its real distance.
-- * distance_km blank: left NULL. It is not invented.
-- * customer_rating 0 or 6: outside the 1-5 scale, so the true rating is
--   unknown. Set to NULL; the trip itself is still valid and kept.
-- * vehicle_id is looked up across schemas via the normalised plate.
INSERT INTO booking.trips (
    trip_id, customer_id, driver_id, vehicle_id,
    trip_date, pickup_time, pickup_area, dropoff_area,
    distance_km, payment_method, status, fare_kes, customer_rating
)
SELECT
    t.trip_id::INT,
    c.customer_id,
    d.driver_id,
    v.vehicle_id,
    t.trip_date::DATE,
    t.pickup_time::TIME,
    t.pickup_area,
    t.dropoff_area,
    ABS(t.distance_km::NUMERIC),
    t.payment_method,
    t.status,
    t.fare_amount::NUMERIC,
    CASE
        WHEN t.customer_rating::SMALLINT BETWEEN 1 AND 5 THEN t.customer_rating::SMALLINT
    END
FROM staging.trips_staging AS t
JOIN booking.customers     AS c ON c.full_name    = t.customer_name
JOIN booking.drivers       AS d ON d.full_name    = t.driver_name
JOIN fleet.vehicles        AS v ON v.plate_number = t.vehicle_plate
ORDER BY t.trip_id::INT;


-- =====================================================================
-- 5. FUEL LOGS and MAINTENANCE LOGS (split the merged event log)
-- =====================================================================
-- The fleet export mixes two kinds of event in one table. event_type
-- decides which clean table a row belongs in; the columns that are
-- always blank for that type are simply not carried over.
INSERT INTO fleet.fuel_logs (
    fuel_log_id, vehicle_id, fill_date, liters, fuel_cost_kes, odometer_km, station_name
)
SELECT
    f.log_id::INT,
    v.vehicle_id,
    f.event_date::DATE,
    f.liters::NUMERIC,
    f.fuel_cost::NUMERIC,
    f.odometer_reading::INT,
    f.station_name
FROM staging.fleet_staging AS f
JOIN fleet.vehicles        AS v ON v.plate_number = f.vehicle_plate
WHERE f.event_type = 'Fuel'
ORDER BY f.log_id::INT;

INSERT INTO fleet.maintenance_logs (
    maintenance_log_id, vehicle_id, service_date, service_type,
    maintenance_cost_kes, mechanic_name, next_service_due
)
SELECT
    f.log_id::INT,
    v.vehicle_id,
    f.event_date::DATE,
    f.service_type,
    f.maintenance_cost::NUMERIC,
    f.mechanic_name,
    f.next_service_due::DATE
FROM staging.fleet_staging AS f
JOIN fleet.vehicles        AS v ON v.plate_number = f.vehicle_plate
WHERE f.event_type = 'Maintenance'
ORDER BY f.log_id::INT;


-- =====================================================================
-- 6. RECONCILIATION: nothing lost between staging and clean tables
-- =====================================================================
SELECT 'fleet.vehicles'         AS table_name, COUNT(*) AS rows FROM fleet.vehicles
UNION ALL SELECT 'fleet.fuel_logs',        COUNT(*) FROM fleet.fuel_logs
UNION ALL SELECT 'fleet.maintenance_logs', COUNT(*) FROM fleet.maintenance_logs
UNION ALL SELECT 'booking.customers',      COUNT(*) FROM booking.customers
UNION ALL SELECT 'booking.drivers',        COUNT(*) FROM booking.drivers
UNION ALL SELECT 'booking.trips',          COUNT(*) FROM booking.trips;

-- Staging vs clean: both differences should be 0.
SELECT
    (SELECT COUNT(*) FROM staging.trips_staging) - (SELECT COUNT(*) FROM booking.trips) AS trips_lost,
    (SELECT COUNT(*) FROM staging.fleet_staging)
      - (SELECT COUNT(*) FROM fleet.fuel_logs)
      - (SELECT COUNT(*) FROM fleet.maintenance_logs)                                  AS fleet_events_lost;
