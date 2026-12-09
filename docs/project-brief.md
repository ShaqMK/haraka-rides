# Project brief

## Scenario

Haraka Rides is a ride-hailing company in Nairobi. Two systems export raw data that has never been cleaned or connected:

- the **bookings system**, which records who rode with whom (`trips.csv`, 406 rows, 18 columns)
- the **fleet system**, which records what it costs to keep each car on the road (`fleet.csv`, 106 rows, 17 columns)

Management wants one clean, connected database so it can answer one question: **which vehicles are actually making us money?**

## The raw files

**`trips.csv`** has one row per booking and is denormalised. Customer, driver and vehicle details are repeated on every row, as a booking app would export them.

**`fleet.csv`** has one row per fuel fill-up *or* maintenance event, and `event_type` says which. Vehicle details repeat on every row. Fuel columns are blank on maintenance rows, and the reverse.

Known problem categories: inconsistent casing, stray whitespace, mixed phone formats, several date formats in one column, money stored as text (`KES 1,320`), invalid values (ratings outside 1–5, negative distances), missing values, exact duplicate rows, and the same vehicle spelled differently across and within the files.

## Phases

| Phase | Goal | Script |
|---|---|---|
| 1. Staging | Load both CSVs as-is with every column as `TEXT`, in a separate staging schema | `sql/01_staging.sql` |
| 2. Profiling | Prove what is wrong before fixing it: variants, formats, NULLs, plates across files | `sql/02_profiling.sql` |
| 3. Schema design | Two clean schemas (`booking`, `fleet`), one canonical vehicles table, a reconciliation key, primary and foreign keys | `sql/04_schema.sql` |
| 4. Clean and load | Standardise staging, then load vehicles, people, trips and the split fuel/maintenance logs, removing exact duplicates | `sql/03_standardise_staging.sql`, `sql/05_load_clean_tables.sql` |
| 5. Analysis | Booking, fleet, cross-schema and subquery questions | `sql/06_analysis.sql` |
| Capstone | Vehicle profitability report and a recommendation | `sql/07_capstone_profitability.sql` |

## Business questions

**Booking side**
- **B1.** Which 5 drivers have completed the most trips?
- **B2.** Which customers have never completed a trip?
- **B3.** Total revenue by payment method, completed trips only.

**Fleet side**
- **F1.** Rank vehicles by total fuel cost.
- **F2.** Which vehicles have had more than 3 maintenance events, and what did they cost?
- **F3.** Is there a vehicle that has never had a fuel log, and how do you prove it?

**Cross-schema**
- **X1.** Completed trips with the vehicle's plate, make and model.
- **X2.** Total revenue per vehicle, keeping vehicles that earned nothing.
- **X3.** Are any vehicles marked "Under Repair" still carrying trips?

**Subquery challenges**
- **S1.** Which customers ride further than average?
- **S2.** Which vehicles spend more on fuel than the average vehicle's total fuel spend?
- **S3.** Is each completed trip's fare above the average fare for its payment method? (correlated subquery)

**Capstone.** For every vehicle: revenue from completed trips, total fuel cost, total maintenance cost and net profit, ranked from most to least profitable, plus a recommendation on the least profitable vehicles.

## Ground rules

1. Staging tables are TEXT, always. Values are cast on the way out of staging, never on the way in.
2. Profile before cleaning.
3. Keep one canonical vehicles table. Every other table points to it by `vehicle_id`.
4. Normalise the plate number before comparing it.
5. Use schema-qualified names in every query.
6. An empty or surprising result can be correct, so check the logic before blaming the data.
