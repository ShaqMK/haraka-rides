-- =====================================================================
-- HARAKA RIDES | 03_standardise_staging.sql
-- Phase 4 (part 1): standardise text inside staging.
--
-- Columns stay TEXT here. This step only makes equal things look equal:
-- casing, whitespace, spellings, phone, date and money formats, and
-- exact duplicates. Type casting and business rules (negative
-- distances, out-of-range ratings) happen in 05_load_clean_tables.sql.
--
-- Pattern for every column: preview the fix with a SELECT, then UPDATE
-- only the rows that actually change (WHERE old <> new).
-- =====================================================================

SET search_path TO staging;


-- =====================================================================
-- HELPER FUNCTIONS (reused by both tables)
-- =====================================================================

-- Parse the four date formats found during profiling.
--   YYYY-MM-DD   ISO
--   DD/MM/YYYY   slashed, 4-digit year
--   DD/MM/YY     slashed, 2-digit year
--   MM-DD-YYYY   dashed, US order (first part never exceeds 12)
CREATE OR REPLACE FUNCTION staging.parse_date(raw TEXT)
RETURNS DATE
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
        WHEN TRIM(raw) ~ '^\d{4}-\d{2}-\d{2}$' THEN TO_DATE(TRIM(raw), 'YYYY-MM-DD')
        WHEN TRIM(raw) ~ '^\d{2}/\d{2}/\d{4}$' THEN TO_DATE(TRIM(raw), 'DD/MM/YYYY')
        WHEN TRIM(raw) ~ '^\d{2}/\d{2}/\d{2}$' THEN TO_DATE(TRIM(raw), 'DD/MM/YY')
        WHEN TRIM(raw) ~ '^\d{2}-\d{2}-\d{4}$' THEN TO_DATE(TRIM(raw), 'MM-DD-YYYY')
    END
$$;

-- Fix the area misspellings found during profiling and collapse
-- repeated spaces ('Ngong  Road'). Unknown values pass through as-is.
CREATE OR REPLACE FUNCTION staging.clean_area(raw TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE INITCAP(REGEXP_REPLACE(TRIM(raw), '\s+', ' ', 'g'))
        WHEN 'Burubburu'  THEN 'Buruburu'
        WHEN 'Cbd'        THEN 'CBD'
        WHEN 'Cbbd'       THEN 'CBD'
        WHEN 'Embakkasi'  THEN 'Embakasi'
        WHEN 'Karren'     THEN 'Karen'
        WHEN 'Kasarrani'  THEN 'Kasarani'
        WHEN 'Kilimmani'  THEN 'Kilimani'
        WHEN 'Langgata'   THEN 'Langata'
        WHEN 'Lavinngton' THEN 'Lavington'
        WHEN 'Parkllands' THEN 'Parklands'
        WHEN 'Runnda'     THEN 'Runda'
        WHEN 'Soutth B'   THEN 'South B'
        WHEN 'Soutth C'   THEN 'South C'
        WHEN 'Westllands' THEN 'Westlands'
        ELSE INITCAP(REGEXP_REPLACE(TRIM(raw), '\s+', ' ', 'g'))
    END
$$;

-- Normalise Kenyan mobile numbers to +254XXXXXXXXX.
-- All three formats found (07XXXXXXXX, 07XX-XXX-XXX, +254...) end in the
-- same 9 digits, so keep those and add the country code.
CREATE OR REPLACE FUNCTION staging.clean_phone(raw TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
        WHEN raw IS NULL OR TRIM(raw) = '' THEN NULL
        ELSE '+254' || RIGHT(REGEXP_REPLACE(raw, '\D', '', 'g'), 9)
    END
$$;

-- Strip the 'KES ' prefix and thousands commas: 'KES 1,320' -> '1320'.
CREATE OR REPLACE FUNCTION staging.clean_money(raw TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT NULLIF(REGEXP_REPLACE(raw, '[^0-9.]', '', 'g'), '')
$$;


-- =====================================================================
-- FLEET_STAGING
-- =====================================================================

/*
 * Exact duplicates
 * Four log_ids (4, 21, 41, 56) were loaded twice, identical in every
 * column. Keep the first physical copy of each, delete the rest.
 */
DELETE FROM fleet_staging AS f
USING fleet_staging AS keep
WHERE f.log_id = keep.log_id
  AND f.ctid   > keep.ctid
  AND f::TEXT  = keep::TEXT;        -- only when the whole row is identical

/*
 * Column: vehicle_plate
 * Tasks: mixed cases, white spaces
 */
-- Sanity check
SELECT DISTINCT vehicle_plate FROM fleet_staging;

-- Normalisation preview
SELECT vehicle_plate, UPPER(TRIM(vehicle_plate)) FROM fleet_staging;

-- Update the table
UPDATE fleet_staging
SET vehicle_plate = UPPER(TRIM(vehicle_plate))
WHERE vehicle_plate <> UPPER(TRIM(vehicle_plate));

/*
 * Column: vehicle_make
 * Tasks: mixed cases, white spaces
 */
SELECT DISTINCT vehicle_make, INITCAP(TRIM(vehicle_make)) FROM fleet_staging;

UPDATE fleet_staging
SET vehicle_make = INITCAP(TRIM(vehicle_make))
WHERE vehicle_make <> INITCAP(TRIM(vehicle_make));

/*
 * Column: vehicle_model
 * Tasks: mixed cases, white spaces
 */
SELECT DISTINCT vehicle_model, INITCAP(TRIM(vehicle_model)) FROM fleet_staging;

UPDATE fleet_staging
SET vehicle_model = INITCAP(TRIM(vehicle_model))
WHERE vehicle_model <> INITCAP(TRIM(vehicle_model));

/*
 * Columns: vehicle_year, vehicle_type, vehicle_status
 * Task: white spaces (values were already consistent; trimming is a
 * cheap guarantee for the next export)
 */
UPDATE fleet_staging
SET vehicle_year = TRIM(vehicle_year)
WHERE vehicle_year <> TRIM(vehicle_year);

UPDATE fleet_staging
SET vehicle_type = TRIM(vehicle_type)
WHERE vehicle_type <> TRIM(vehicle_type);

UPDATE fleet_staging
SET vehicle_status = TRIM(vehicle_status)
WHERE vehicle_status <> TRIM(vehicle_status);

/*
 * Column: event_type
 * Tasks: mixed cases, white spaces ('FUEL', 'fuel', 'maintenance', ...)
 */
SELECT DISTINCT event_type, INITCAP(TRIM(event_type)) FROM fleet_staging;

UPDATE fleet_staging
SET event_type = INITCAP(TRIM(event_type))
WHERE event_type <> INITCAP(TRIM(event_type));

/*
 * Columns: event_date, next_service_due
 * Task: four date formats -> ISO 'YYYY-MM-DD'
 */
SELECT event_date, staging.parse_date(event_date) FROM fleet_staging;

UPDATE fleet_staging
SET event_date = TO_CHAR(staging.parse_date(event_date), 'YYYY-MM-DD')
WHERE event_date <> TO_CHAR(staging.parse_date(event_date), 'YYYY-MM-DD');

UPDATE fleet_staging
SET next_service_due = TO_CHAR(staging.parse_date(next_service_due), 'YYYY-MM-DD')
WHERE next_service_due <> TO_CHAR(staging.parse_date(next_service_due), 'YYYY-MM-DD');

/*
 * Columns: fuel_cost, maintenance_cost
 * Task: currency prefix and thousands separator ('KES 4,914' -> '4914')
 */
SELECT fuel_cost, staging.clean_money(fuel_cost)
FROM fleet_staging
WHERE fuel_cost LIKE 'KES%';

UPDATE fleet_staging
SET fuel_cost = staging.clean_money(fuel_cost)
WHERE fuel_cost <> staging.clean_money(fuel_cost);

UPDATE fleet_staging
SET maintenance_cost = staging.clean_money(maintenance_cost)
WHERE maintenance_cost <> staging.clean_money(maintenance_cost);

/*
 * Column: station_name
 * Tasks: mixed cases, white spaces ('  Ola Energy Langata  ',
 * 'OLA ENERGY LANGATA')
 */
SELECT DISTINCT station_name, INITCAP(TRIM(station_name)) FROM fleet_staging;

UPDATE fleet_staging
SET station_name = INITCAP(TRIM(station_name))
WHERE station_name <> INITCAP(TRIM(station_name));

/*
 * Column: mechanic_name
 * Tasks: mixed cases, white spaces.
 * INITCAP alone would turn 'CarCare Kenya' into 'Carcare Kenya', so the
 * two brand names with internal capitals are mapped explicitly.
 */
SELECT DISTINCT mechanic_name FROM fleet_staging ORDER BY 1;

UPDATE fleet_staging
SET mechanic_name = CASE LOWER(TRIM(mechanic_name))
                        WHEN 'carcare kenya'   THEN 'CarCare Kenya'
                        WHEN 'autofix nairobi' THEN 'AutoFix Nairobi'
                        ELSE INITCAP(TRIM(mechanic_name))
                    END
WHERE mechanic_name IS NOT NULL;

/*
 * Column: service_type
 * Task: white spaces (already consistent)
 */
UPDATE fleet_staging
SET service_type = TRIM(service_type)
WHERE service_type <> TRIM(service_type);


-- =====================================================================
-- TRIPS_STAGING
-- =====================================================================

/*
 * Exact duplicates
 * Six trip_ids (11, 46, 79, 91, 112, 131) were double-submitted.
 * Removed before any other change, while the copies are still
 * byte-for-byte identical.
 */
DELETE FROM trips_staging AS t
USING trips_staging AS keep
WHERE t.trip_id = keep.trip_id
  AND t.ctid    > keep.ctid
  AND t::TEXT   = keep::TEXT;

/*
 * Columns: customer_name, driver_name
 * Tasks: mixed cases, white spaces ('  Felix Wekesa  ', 'FELIX WEKESA')
 */
SELECT DISTINCT customer_name, INITCAP(TRIM(customer_name)) FROM trips_staging;

UPDATE trips_staging
SET customer_name = INITCAP(TRIM(customer_name))
WHERE customer_name <> INITCAP(TRIM(customer_name));

UPDATE trips_staging
SET driver_name = INITCAP(TRIM(driver_name))
WHERE driver_name <> INITCAP(TRIM(driver_name));

/*
 * Columns: customer_phone, driver_phone
 * Task: three formats -> +254XXXXXXXXX. Missing phones stay NULL.
 */
SELECT customer_phone, staging.clean_phone(customer_phone) FROM trips_staging;

UPDATE trips_staging
SET customer_phone = staging.clean_phone(customer_phone)
WHERE customer_phone <> staging.clean_phone(customer_phone);

UPDATE trips_staging
SET driver_phone = staging.clean_phone(driver_phone)
WHERE driver_phone <> staging.clean_phone(driver_phone);

/*
 * Columns: customer_area, pickup_area, dropoff_area
 * Tasks: casing, double spaces and 14 misspellings ('Soutth B', 'Cbbd')
 */
SELECT DISTINCT pickup_area, staging.clean_area(pickup_area)
FROM trips_staging
WHERE pickup_area <> staging.clean_area(pickup_area);

UPDATE trips_staging
SET customer_area = staging.clean_area(customer_area)
WHERE customer_area <> staging.clean_area(customer_area);

UPDATE trips_staging
SET pickup_area = staging.clean_area(pickup_area)
WHERE pickup_area <> staging.clean_area(pickup_area);

UPDATE trips_staging
SET dropoff_area = staging.clean_area(dropoff_area)
WHERE dropoff_area <> staging.clean_area(dropoff_area);

/*
 * Columns: vehicle_plate, vehicle_make, vehicle_model
 * Same fixes as fleet. The plate is the reconciliation key between the
 * two systems, so it MUST be normalised identically in both tables.
 */
UPDATE trips_staging
SET vehicle_plate = UPPER(TRIM(vehicle_plate))
WHERE vehicle_plate <> UPPER(TRIM(vehicle_plate));

UPDATE trips_staging
SET vehicle_make = INITCAP(TRIM(vehicle_make))
WHERE vehicle_make <> INITCAP(TRIM(vehicle_make));

UPDATE trips_staging
SET vehicle_model = INITCAP(TRIM(vehicle_model))
WHERE vehicle_model <> INITCAP(TRIM(vehicle_model));

/*
 * Column: trip_date
 * Task: four date formats -> ISO
 */
UPDATE trips_staging
SET trip_date = TO_CHAR(staging.parse_date(trip_date), 'YYYY-MM-DD')
WHERE trip_date <> TO_CHAR(staging.parse_date(trip_date), 'YYYY-MM-DD');

/*
 * Column: payment_method
 * Task: 10 spellings -> Cash, Card, M-Pesa
 */
SELECT DISTINCT payment_method FROM trips_staging ORDER BY 1;

UPDATE trips_staging
SET payment_method = CASE
                         WHEN LOWER(TRIM(payment_method)) IN ('mpesa', 'm-pesa') THEN 'M-Pesa'
                         ELSE INITCAP(TRIM(payment_method))
                     END;

/*
 * Column: status
 * Task: 11 spellings -> Completed, Cancelled, No-Show
 * 'Complete' is a short form of Completed; 'No Show' of No-Show.
 */
SELECT DISTINCT status FROM trips_staging ORDER BY 1;

UPDATE trips_staging
SET status = CASE
                 WHEN LOWER(TRIM(status)) IN ('completed', 'complete') THEN 'Completed'
                 WHEN LOWER(TRIM(status)) = 'cancelled'                THEN 'Cancelled'
                 WHEN LOWER(TRIM(status)) IN ('no-show', 'no show')    THEN 'No-Show'
                 ELSE TRIM(status)
             END;

/*
 * Column: fare_amount
 * Task: currency prefix and commas ('KES 1,320' -> '1320')
 */
UPDATE trips_staging
SET fare_amount = staging.clean_money(fare_amount)
WHERE fare_amount <> staging.clean_money(fare_amount);

/*
 * Column: customer_rating
 * Task: the literal text 'NULL' is not a rating -> real NULL.
 * (Out-of-range 0 and 6 are handled as a business rule at load time.)
 */
UPDATE trips_staging
SET customer_rating = NULL
WHERE UPPER(TRIM(customer_rating)) IN ('NULL', '');


-- =====================================================================
-- CHECKS: every categorical column now has one spelling per value
-- =====================================================================
SELECT 'event_type' AS col, event_type AS val, COUNT(*) FROM fleet_staging GROUP BY 2
UNION ALL SELECT 'status',         status,         COUNT(*) FROM trips_staging GROUP BY 2
UNION ALL SELECT 'payment_method', payment_method, COUNT(*) FROM trips_staging GROUP BY 2
ORDER BY 1, 2;

-- Expect 102 fleet rows and 400 trip rows after removing duplicates.
SELECT (SELECT COUNT(*) FROM fleet_staging) AS fleet_rows,
       (SELECT COUNT(*) FROM trips_staging) AS trip_rows;
