-- =====================================================================
-- HARAKA RIDES | 06_analysis.sql
-- Phase 5: business questions on the clean model.
-- Every table is schema-qualified, so each query shows at a glance
-- whether it stays in one schema or crosses between them.
-- =====================================================================


-- =====================================================================
-- BOOKING-SIDE QUESTIONS
-- =====================================================================

-- ---------------------------------------------------------------------
-- B1. Which 5 drivers have completed the most trips?
-- "Completed" = booking.trips.status = 'Completed'. Cancelled and
-- no-show bookings never happened, so they do not count.
-- RANK() keeps anyone level with 5th place instead of cutting them off
-- at random (three drivers share 2nd place on 28 trips).
-- ---------------------------------------------------------------------
WITH driver_trips AS (
    SELECT
        d.full_name                          AS driver,
        COUNT(*)                             AS completed_trips,
        SUM(t.fare_kes)                      AS revenue_kes,
        RANK() OVER (ORDER BY COUNT(*) DESC) AS trip_rank
    FROM booking.trips   AS t
    JOIN booking.drivers AS d ON d.driver_id = t.driver_id
    WHERE t.status = 'Completed'
    GROUP BY d.driver_id, d.full_name
)
SELECT trip_rank, driver, completed_trips, revenue_kes
FROM driver_trips
WHERE trip_rank <= 5
ORDER BY trip_rank, driver;


-- ---------------------------------------------------------------------
-- B2. Which customers have never completed a trip?
-- An anti-join: LEFT JOIN to their COMPLETED trips and keep customers
-- with nothing on the other side. The status filter must sit in the
-- ON clause: in WHERE it would turn the LEFT JOIN back into an inner
-- join and hide exactly the customers we are looking for.
-- Result: none. All 29 customers have at least one completed trip;
-- an empty result is the correct answer here.
-- ---------------------------------------------------------------------
SELECT
    c.customer_id,
    c.full_name
FROM booking.customers AS c
LEFT JOIN booking.trips AS t
       ON t.customer_id = c.customer_id
      AND t.status = 'Completed'
WHERE t.trip_id IS NULL;

-- Proof the empty result is real, not a broken join: every customer's
-- completed-trip count, lowest first.
SELECT
    c.full_name,
    COUNT(t.trip_id) AS completed_trips
FROM booking.customers AS c
LEFT JOIN booking.trips AS t
       ON t.customer_id = c.customer_id
      AND t.status = 'Completed'
GROUP BY c.customer_id, c.full_name
ORDER BY completed_trips, c.full_name
LIMIT 5;


-- ---------------------------------------------------------------------
-- B3. Total revenue by payment method (completed trips only)
-- Filter: status = 'Completed'. Group: payment_method.
-- ---------------------------------------------------------------------
SELECT
    payment_method,
    COUNT(*)                                          AS completed_trips,
    SUM(fare_kes)                                     AS revenue_kes,
    ROUND(100.0 * SUM(fare_kes) / SUM(SUM(fare_kes)) OVER (), 1) AS revenue_share_pct
FROM booking.trips
WHERE status = 'Completed'
GROUP BY payment_method
ORDER BY revenue_kes DESC;


-- =====================================================================
-- FLEET-SIDE QUESTIONS
-- =====================================================================

-- ---------------------------------------------------------------------
-- F1. Rank vehicles by total fuel cost
-- vehicles + fuel_logs. A plain JOIN would silently drop any vehicle
-- with no fill-ups, so LEFT JOIN and COALESCE to 0 keeps the full fleet
-- in the ranking.
-- ---------------------------------------------------------------------
SELECT
    RANK() OVER (ORDER BY COALESCE(SUM(f.fuel_cost_kes), 0) DESC) AS fuel_rank,
    v.plate_number,
    v.make || ' ' || v.model             AS vehicle,
    COUNT(f.fuel_log_id)                 AS fill_ups,
    COALESCE(SUM(f.liters), 0)           AS total_liters,
    COALESCE(SUM(f.fuel_cost_kes), 0)    AS total_fuel_cost_kes
FROM fleet.vehicles       AS v
LEFT JOIN fleet.fuel_logs AS f ON f.vehicle_id = v.vehicle_id
GROUP BY v.vehicle_id, v.plate_number, v.make, v.model
ORDER BY fuel_rank, v.plate_number;


-- ---------------------------------------------------------------------
-- F2. Vehicles with more than 3 maintenance events, and their spend
-- The condition is on a COUNT, which only exists after grouping, so it
-- goes in HAVING, not WHERE.
-- ---------------------------------------------------------------------
SELECT
    v.plate_number,
    v.make || ' ' || v.model         AS vehicle,
    v.status,
    COUNT(*)                         AS maintenance_events,
    SUM(m.maintenance_cost_kes)      AS total_maintenance_kes
FROM fleet.maintenance_logs AS m
JOIN fleet.vehicles         AS v ON v.vehicle_id = m.vehicle_id
GROUP BY v.vehicle_id, v.plate_number, v.make, v.model, v.status
HAVING COUNT(*) > 3
ORDER BY maintenance_events DESC, total_maintenance_kes DESC;


-- ---------------------------------------------------------------------
-- F3. Is there a vehicle that has never had a fuel log?
-- Anti-join with NOT EXISTS. Result: KDE169J (Mazda Demio).
-- ---------------------------------------------------------------------
SELECT
    v.plate_number,
    v.make || ' ' || v.model AS vehicle,
    v.status
FROM fleet.vehicles AS v
WHERE NOT EXISTS (
    SELECT 1
    FROM fleet.fuel_logs AS f
    WHERE f.vehicle_id = v.vehicle_id
);

-- Proving it is a genuine absence and not a mismatched key: go back to
-- the raw export and match the plate loosely (ignoring case and every
-- space). If a fuel row existed under some other spelling, it would
-- show up here. KDE169J has 1 maintenance event and 0 fuel events in
-- the raw data, yet it carried 30 bookings, 19 of them completed (see X2).
-- A car cannot do 19 paid trips on no fuel: the fill-ups are missing
-- from the fleet system, which matters for the capstone.
SELECT
    LOWER(event_type)  AS raw_event_type,
    COUNT(*)           AS raw_rows
FROM staging.fleet_staging
WHERE REGEXP_REPLACE(UPPER(vehicle_plate), '\s', '', 'g') = 'KDE169J'
GROUP BY 1;


-- =====================================================================
-- CROSS-SCHEMA QUESTIONS (booking <-> fleet)
-- =====================================================================

-- ---------------------------------------------------------------------
-- X1. Completed trips with the vehicle's plate, make and model
-- The simplest cross-schema join: booking.trips -> fleet.vehicles.
-- ---------------------------------------------------------------------
SELECT
    t.trip_id,
    t.trip_date,
    v.plate_number,
    v.make,
    v.model,
    t.distance_km,
    t.fare_kes
FROM booking.trips  AS t
JOIN fleet.vehicles AS v ON v.vehicle_id = t.vehicle_id
WHERE t.status = 'Completed'
ORDER BY t.trip_date, t.trip_id;


-- ---------------------------------------------------------------------
-- X2. Total revenue per vehicle (completed trips only)
-- Start from fleet.vehicles and LEFT JOIN trips, with the status filter
-- in the ON clause, so vehicles that earned nothing stay in the result
-- with 0 instead of vanishing.
-- Result: KDB869I (Toyota Probox, Under Repair) earned KES 0.
-- ---------------------------------------------------------------------
SELECT
    v.plate_number,
    v.make || ' ' || v.model        AS vehicle,
    v.status,
    COUNT(t.trip_id)                AS completed_trips,
    COALESCE(SUM(t.fare_kes), 0)    AS revenue_kes
FROM fleet.vehicles     AS v
LEFT JOIN booking.trips AS t
       ON t.vehicle_id = v.vehicle_id
      AND t.status = 'Completed'
GROUP BY v.vehicle_id, v.plate_number, v.make, v.model, v.status
ORDER BY revenue_kes DESC;


-- ---------------------------------------------------------------------
-- X3. Vehicles marked 'Under Repair' that still carry trips
-- Result: none. KDB869I is the only vehicle under repair and has no
-- bookings at all. If a row did appear, it would mean either the fleet
-- status is out of date or an unsafe car is carrying passengers, both
-- of which need fixing immediately.
-- ---------------------------------------------------------------------
SELECT
    v.plate_number,
    v.status,
    t.trip_id,
    t.trip_date,
    t.status AS trip_status
FROM fleet.vehicles AS v
JOIN booking.trips  AS t ON t.vehicle_id = v.vehicle_id
WHERE v.status = 'Under Repair';


-- =====================================================================
-- SUBQUERY CHALLENGES
-- =====================================================================

-- ---------------------------------------------------------------------
-- S1. Which customers ride further than average?
-- "Average" here = the average distance of ONE completed trip across
-- the whole company. A customer rides further than average when their
-- own average completed-trip distance is above that figure.
-- The company figure is a single value, so a scalar subquery works.
-- (Window alternative: AVG(distance_km) OVER () in a CTE.)
-- Trips with an unknown distance are ignored by AVG.
-- ---------------------------------------------------------------------
SELECT
    c.full_name,
    COUNT(t.distance_km)           AS trips_with_distance,
    ROUND(AVG(t.distance_km), 1)   AS avg_trip_km,
    ROUND((SELECT AVG(distance_km)
           FROM booking.trips
           WHERE status = 'Completed'), 1) AS company_avg_km
FROM booking.trips     AS t
JOIN booking.customers AS c ON c.customer_id = t.customer_id
WHERE t.status = 'Completed'
GROUP BY c.customer_id, c.full_name
HAVING AVG(t.distance_km) > (
    SELECT AVG(distance_km)
    FROM booking.trips
    WHERE status = 'Completed'
)
ORDER BY avg_trip_km DESC;


-- ---------------------------------------------------------------------
-- S2. Which vehicles spend more on fuel than the average vehicle?
-- An average OF AN AGGREGATE: first total each vehicle's fuel spend,
-- then average those totals. AVG(fuel_cost_kes) over raw fuel_logs
-- would be the average fill-up, a different (and wrong) number.
-- The average is taken over vehicles that refuel at all; KDE169J has
-- no fuel logs and including it as 0 would drag the benchmark down.
-- ---------------------------------------------------------------------
WITH vehicle_fuel AS (
    SELECT
        vehicle_id,
        SUM(fuel_cost_kes) AS total_fuel_kes
    FROM fleet.fuel_logs
    GROUP BY vehicle_id
)
SELECT
    v.plate_number,
    v.make || ' ' || v.model                                   AS vehicle,
    vf.total_fuel_kes,
    ROUND((SELECT AVG(total_fuel_kes) FROM vehicle_fuel), 0)   AS avg_vehicle_fuel_kes
FROM vehicle_fuel   AS vf
JOIN fleet.vehicles AS v ON v.vehicle_id = vf.vehicle_id
WHERE vf.total_fuel_kes > (SELECT AVG(total_fuel_kes) FROM vehicle_fuel)
ORDER BY vf.total_fuel_kes DESC, v.plate_number;


-- ---------------------------------------------------------------------
-- S3. Is each completed trip's fare above the average for its payment
-- method?
-- A correlated subquery: the inner AVG is recalculated for each outer
-- row, using that row's payment_method.
-- ---------------------------------------------------------------------
SELECT
    t.trip_id,
    t.payment_method,
    t.fare_kes,
    ROUND((
        SELECT AVG(t2.fare_kes)
        FROM booking.trips AS t2
        WHERE t2.status = 'Completed'
          AND t2.payment_method = t.payment_method      -- the correlation
    ), 2) AS method_avg_fare_kes,
    t.fare_kes > (
        SELECT AVG(t2.fare_kes)
        FROM booking.trips AS t2
        WHERE t2.status = 'Completed'
          AND t2.payment_method = t.payment_method
    ) AS above_method_avg
FROM booking.trips AS t
WHERE t.status = 'Completed'
ORDER BY t.payment_method, t.fare_kes DESC;

-- Summary of S3: how many completed trips beat their method's average.
SELECT
    t.payment_method,
    COUNT(*) FILTER (
        WHERE t.fare_kes > (
            SELECT AVG(t2.fare_kes)
            FROM booking.trips AS t2
            WHERE t2.status = 'Completed'
              AND t2.payment_method = t.payment_method
        )
    )         AS above_avg,
    COUNT(*)  AS completed_trips
FROM booking.trips AS t
WHERE t.status = 'Completed'
GROUP BY t.payment_method
ORDER BY t.payment_method;
