-- =====================================================================
-- HARAKA RIDES | 07_capstone_profitability.sql
-- Capstone: which vehicles are actually making us money?
--
-- For every vehicle: revenue from completed trips, total fuel cost,
-- total maintenance cost and net profit, ranked best to worst.
--
-- Why CTEs: three separate aggregates from three different tables.
-- Joining trips, fuel_logs and maintenance_logs directly to each other
-- would multiply rows (every trip x every fill-up x every service) and
-- inflate every SUM. Aggregating each source on its own first, to one
-- row per vehicle, and then joining those is the safe way.
--
-- Period covered: January to June 2025 (both exports).
-- =====================================================================

WITH revenue AS (
    SELECT
        vehicle_id,
        COUNT(*)      AS completed_trips,
        SUM(fare_kes) AS revenue_kes
    FROM booking.trips
    WHERE status = 'Completed'
    GROUP BY vehicle_id
),
fuel AS (
    SELECT
        vehicle_id,
        SUM(fuel_cost_kes) AS fuel_cost_kes
    FROM fleet.fuel_logs
    GROUP BY vehicle_id
),
maintenance AS (
    SELECT
        vehicle_id,
        COUNT(*)                  AS services,
        SUM(maintenance_cost_kes) AS maintenance_cost_kes
    FROM fleet.maintenance_logs
    GROUP BY vehicle_id
),
profit AS (
    SELECT
        v.plate_number,
        v.make || ' ' || v.model                 AS vehicle,
        v.status,
        COALESCE(r.completed_trips, 0)           AS completed_trips,
        COALESCE(r.revenue_kes, 0)               AS revenue_kes,
        COALESCE(f.fuel_cost_kes, 0)             AS fuel_cost_kes,
        COALESCE(m.services, 0)                  AS services,
        COALESCE(m.maintenance_cost_kes, 0)      AS maintenance_cost_kes,
        COALESCE(r.revenue_kes, 0)
          - COALESCE(f.fuel_cost_kes, 0)
          - COALESCE(m.maintenance_cost_kes, 0)  AS net_profit_kes
    FROM fleet.vehicles      AS v                 -- every vehicle, even with no trips
    LEFT JOIN revenue        AS r ON r.vehicle_id = v.vehicle_id
    LEFT JOIN fuel           AS f ON f.vehicle_id = v.vehicle_id
    LEFT JOIN maintenance    AS m ON m.vehicle_id = v.vehicle_id
)
SELECT
    RANK() OVER (ORDER BY net_profit_kes DESC) AS profit_rank,
    plate_number,
    vehicle,
    status,
    completed_trips,
    revenue_kes,
    fuel_cost_kes,
    maintenance_cost_kes,
    net_profit_kes,
    CASE
        WHEN revenue_kes > 0
        THEN ROUND(100.0 * (fuel_cost_kes + maintenance_cost_kes) / revenue_kes, 0)
    END AS cost_to_revenue_pct
FROM profit
ORDER BY profit_rank;

-- Fleet totals for the same period.
SELECT
    SUM(fare_kes) FILTER (WHERE status = 'Completed') AS total_revenue_kes,
    (SELECT SUM(fuel_cost_kes)        FROM fleet.fuel_logs)        AS total_fuel_kes,
    (SELECT SUM(maintenance_cost_kes) FROM fleet.maintenance_logs) AS total_maintenance_kes
FROM booking.trips;
