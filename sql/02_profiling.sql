-- =====================================================================
-- HARAKA RIDES | 02_profiling.sql
-- Phase 2: prove what is wrong before fixing anything.
-- Read-only: every statement here is a SELECT. Findings are recorded in
-- the comments and summarised in docs/data-quality-report.md.
-- =====================================================================

SET search_path TO staging;


-- =====================================================================
-- FLEET_STAGING
-- =====================================================================

-- Row count: 106
SELECT COUNT(*) AS row_count FROM fleet_staging;

-- log_id should be unique. Four log_ids appear twice (4, 21, 41, 56).
-- ctid (the physical row address) tells the two copies apart.
SELECT ctid, *
FROM fleet_staging
WHERE log_id IN (
    SELECT log_id
    FROM fleet_staging
    GROUP BY log_id
    HAVING COUNT(*) > 1
)
ORDER BY log_id;

-- Are the repeats EXACT copies of each other? Yes: 2 rows, 1 distinct row each.
SELECT log_id,
       COUNT(*)            AS copies,
       COUNT(DISTINCT f.*) AS distinct_versions
FROM fleet_staging AS f
GROUP BY log_id
HAVING COUNT(*) > 1;

-- No missing log_ids.
SELECT COUNT(*) AS missing_log_id FROM fleet_staging WHERE log_id IS NULL;

-- vehicle_plate: 30 raw spellings collapse to 12 real vehicles once
-- casing and stray spaces are removed (e.g. 'kda496f', ' KDA496F ').
SELECT COUNT(DISTINCT vehicle_plate)              AS raw_spellings,
       COUNT(DISTINCT UPPER(TRIM(vehicle_plate))) AS real_plates
FROM fleet_staging;

-- Each normalised plate has exactly one make/model/year/type/status:
-- vehicle attributes only differ by casing.
SELECT UPPER(TRIM(vehicle_plate)) AS plate,
       COUNT(*)                   AS events,
       COUNT(DISTINCT LOWER(TRIM(vehicle_make)) || LOWER(TRIM(vehicle_model))
             || vehicle_year || vehicle_type || vehicle_status) AS attribute_versions
FROM fleet_staging
GROUP BY 1
ORDER BY 1;

-- Categorical columns: variants of the same value.
-- event_type: 6 spellings of 2 values (Fuel, FUEL, fuel, Maintenance, ...)
SELECT event_type, COUNT(*) FROM fleet_staging GROUP BY event_type ORDER BY 1;
SELECT vehicle_make, COUNT(*) FROM fleet_staging GROUP BY vehicle_make ORDER BY 1;
SELECT vehicle_model, COUNT(*) FROM fleet_staging GROUP BY vehicle_model ORDER BY 1;
SELECT vehicle_type, vehicle_status, COUNT(*) FROM fleet_staging GROUP BY 1, 2 ORDER BY 1;
SELECT station_name, COUNT(*) FROM fleet_staging GROUP BY station_name ORDER BY 1;
SELECT mechanic_name, COUNT(*) FROM fleet_staging GROUP BY mechanic_name ORDER BY 1;
SELECT service_type, COUNT(*) FROM fleet_staging GROUP BY service_type ORDER BY 1;

-- Date formats in event_date and next_service_due: four patterns.
--   YYYY-MM-DD, DD/MM/YYYY, DD/MM/YY and MM-DD-YYYY.
-- Dashed non-ISO dates must be MM-DD: the first part never exceeds 12.
-- Slashed dates must be DD/MM: the first part goes up to 28.
SELECT
    CASE
        WHEN event_date ~ '^\d{4}-\d{2}-\d{2}$' THEN 'YYYY-MM-DD'
        WHEN event_date ~ '^\d{2}/\d{2}/\d{4}$' THEN 'DD/MM/YYYY'
        WHEN event_date ~ '^\d{2}/\d{2}/\d{2}$' THEN 'DD/MM/YY'
        WHEN event_date ~ '^\d{2}-\d{2}-\d{4}$' THEN 'MM-DD-YYYY'
        ELSE 'other'
    END      AS date_pattern,
    COUNT(*) AS row_count
FROM fleet_staging
GROUP BY 1
ORDER BY 2 DESC;

-- Money stored as text: some values carry a 'KES ' prefix and a
-- thousands comma, e.g. 'KES 4,914'.
SELECT COUNT(*) FILTER (WHERE fuel_cost        LIKE 'KES%') AS fuel_cost_with_prefix,
       COUNT(*) FILTER (WHERE maintenance_cost LIKE 'KES%') AS maint_cost_with_prefix
FROM fleet_staging;

-- Fuel is always billed at KES 182 per litre: 0 rows break the rule.
SELECT COUNT(*) AS fuel_rows_off_price
FROM fleet_staging
WHERE LOWER(event_type) = 'fuel'
  AND REPLACE(REPLACE(fuel_cost, 'KES ', ''), ',', '')::NUMERIC <> liters::NUMERIC * 182;

-- NULLs by event type. Expected, not missing: fuel rows have no
-- service columns and maintenance rows have no fuel columns.
SELECT LOWER(event_type)                     AS event_type,
       COUNT(*)                              AS rows,
       COUNT(liters)                         AS liters,
       COUNT(fuel_cost)                      AS fuel_cost,
       COUNT(odometer_reading)               AS odometer,
       COUNT(station_name)                   AS station,
       COUNT(service_type)                   AS service_type,
       COUNT(maintenance_cost)               AS maint_cost,
       COUNT(mechanic_name)                  AS mechanic,
       COUNT(next_service_due)               AS next_due
FROM fleet_staging
GROUP BY 1;


-- =====================================================================
-- TRIPS_STAGING
-- =====================================================================

-- 406 rows, but only 400 distinct rows: 6 exact duplicates.
SELECT COUNT(*) AS row_count, COUNT(DISTINCT t.*) AS distinct_rows
FROM trips_staging AS t;

SELECT trip_id, COUNT(*) AS copies, COUNT(DISTINCT t.*) AS distinct_versions
FROM trips_staging AS t
GROUP BY trip_id
HAVING COUNT(*) > 1
ORDER BY trip_id::INT;

-- status: 11 spellings of 3 values, including 'Complete' and 'No Show'.
SELECT status, COUNT(*) FROM trips_staging GROUP BY status ORDER BY 1;

-- payment_method: 10 spellings of 3 values ('mpesa', 'M-PESA', ...).
SELECT payment_method, COUNT(*) FROM trips_staging GROUP BY payment_method ORDER BY 1;

-- customer_rating: valid range is 1-5. Found 0s, 6s, blanks and the
-- literal text 'NULL'.
SELECT customer_rating, COUNT(*) FROM trips_staging GROUP BY customer_rating ORDER BY 1;

-- distance_km: negative values and blanks.
SELECT COUNT(*) FILTER (WHERE distance_km::NUMERIC < 0) AS negative,
       COUNT(*) FILTER (WHERE distance_km IS NULL)      AS missing
FROM trips_staging;

-- Pricing rule: fare = 100 + 45 x distance (rounded) on every
-- completed trip. It holds for ALL negative distances too when the sign
-- is dropped, which proves the minus sign is a typo, not a bad trip.
SELECT SIGN(distance_km::NUMERIC) AS distance_sign,
       COUNT(*)                   AS completed_trips,
       COUNT(*) FILTER (
           WHERE ABS(REPLACE(REPLACE(fare_amount, 'KES ', ''), ',', '')::NUMERIC
                     - ROUND(100 + 45 * ABS(distance_km::NUMERIC))) <= 1
       )                          AS match_pricing_rule
FROM trips_staging
WHERE LOWER(status) LIKE 'complete%'
  AND distance_km IS NOT NULL
GROUP BY 1;

-- Areas: 14 real areas hidden behind 14 bad variants: 13 typos
-- ('Soutth B', 'Kasarrani', 'Cbbd', ...) plus a double space ('Ngong  Road').
SELECT INITCAP(TRIM(area)) AS area, COUNT(*)
FROM (
    SELECT pickup_area   AS area FROM trips_staging
    UNION ALL SELECT dropoff_area  FROM trips_staging
    UNION ALL SELECT customer_area FROM trips_staging
) AS a
GROUP BY 1
ORDER BY 1;

-- Phone formats: 07XXXXXXXX, 07XX-XXX-XXX, +2547XXXXXXXX and blanks.
SELECT
    CASE
        WHEN customer_phone IS NULL              THEN 'missing'
        WHEN customer_phone ~ '^\+254\d{9}$'     THEN '+254XXXXXXXXX'
        WHEN customer_phone ~ '^0\d{3}-\d{3}-\d{3}$' THEN '07XX-XXX-XXX'
        WHEN customer_phone ~ '^0\d{9}$'         THEN '07XXXXXXXX'
        ELSE 'other'
    END      AS phone_pattern,
    COUNT(*) AS row_count
FROM trips_staging
GROUP BY 1
ORDER BY 2 DESC;

-- Customers: once names are normalised, 29 people. Each name maps to
-- exactly one phone number when the phone is present, so name + phone
-- identifies a person and rows with a missing phone can still be matched.
SELECT INITCAP(TRIM(customer_name))                                         AS customer,
       COUNT(*)                                                             AS trips,
       COUNT(DISTINCT RIGHT(REGEXP_REPLACE(customer_phone, '\D', '', 'g'), 9)) AS phone_numbers,
       COUNT(*) FILTER (WHERE customer_phone IS NULL)                       AS rows_missing_phone
FROM trips_staging
GROUP BY 1
ORDER BY 1;

-- Drivers: 14 people, one phone each.
SELECT INITCAP(TRIM(driver_name))                                         AS driver,
       COUNT(*)                                                           AS trips,
       COUNT(DISTINCT RIGHT(REGEXP_REPLACE(driver_phone, '\D', '', 'g'), 9)) AS phone_numbers
FROM trips_staging
GROUP BY 1
ORDER BY 1;

-- Plates across BOTH files after normalising: 12 in fleet, 11 in trips.
-- Every trip plate exists in fleet. KDB869I (Under Repair) has no trips.
SELECT COALESCE(f.plate, t.plate) AS plate,
       f.plate IS NOT NULL        AS in_fleet,
       t.plate IS NOT NULL        AS in_trips
FROM (SELECT DISTINCT UPPER(TRIM(vehicle_plate)) AS plate FROM fleet_staging) AS f
FULL JOIN (SELECT DISTINCT UPPER(TRIM(vehicle_plate)) AS plate FROM trips_staging) AS t
       ON f.plate = t.plate
ORDER BY 1;
