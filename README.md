# Haraka Rides: Data Cleaning, Modelling and Profitability Analysis (PostgreSQL)

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-336791?logo=postgresql&logoColor=white)
![Focus](https://img.shields.io/badge/focus-data%20cleaning%20%7C%20data%20modelling%20%7C%20SQL%20analysis-informational)

An end-to-end SQL project for **Haraka Rides**, a Nairobi ride-hailing company. Two raw exports were never cleaned or connected: one from the bookings system and one from the fleet system. This project stages them, profiles them, cleans them into a normalised two-schema PostgreSQL database and answers the question management cares about:

> **Which vehicles are actually making us money?**

---

## Headline result

| | |
|---|---|
| **Period** | January to June 2025 |
| **Revenue** | KES 286,491 from 320 completed trips |
| **Running costs** | KES 1,055,195 (fuel 378,560 + maintenance 676,635) |
| **Vehicles losing money** | 11 of 12, and the 12th looks profitable only because its fuel logs are missing |
| **Biggest cost driver** | Maintenance: 64% of running costs, and an oil change costs on average about twice as much as an engine repair |
| **Worst asset** | KDB869I (Toyota Probox): under repair, no trips, −KES 128,452 |

**Recommendation:** make a repair-or-retire decision on KDB869I, put the under-used Toyota Wish (KDE501G) on a 60-day review, and audit maintenance invoices across the fleet. Full analysis: [`docs/findings.md`](docs/findings.md).

---

## The data problem

| | Bookings export | Fleet export |
|---|---|---|
| Rows | 406 (18 columns) | 106 (17 columns) |
| Shape | One row per trip, denormalised | Fuel and maintenance events mixed in one log |
| Duplicates | 6 exact duplicate rows | 4 exact duplicate rows |
| Example mess | 11 spellings of 3 trip statuses, 3 phone formats, 14 misspelled areas, negative distances, ratings of 0 and 6 | 30 spellings of 12 plate numbers, `KES 4,914` stored as text |
| Shared problem | Four date formats in the same column; the vehicle plate is the only link between the two systems |

Every issue, how it was found and how it was fixed: [`docs/data-quality-report.md`](docs/data-quality-report.md).

## The clean model

```
staging                fleet                      booking
───────                ─────                      ───────
fleet_staging  ──►     vehicles  ◄────────────┐   customers
trips_staging  ──►     fuel_logs              ├── trips ──► customers, drivers
                       maintenance_logs       │   drivers
                                              └── (cross-schema FK: trips.vehicle_id)
```

- **One canonical `fleet.vehicles` table.** The fleet system owns what a car is. Trips point to it through a cross-schema foreign key.
- **The normalised plate (`UPPER(TRIM(plate))`) is the reconciliation key**, used once at load time to give every trip and log a `vehicle_id`.
- **Customers and drivers are separate entities.** Two people share a name across the two roles but have different phone numbers.

ERD and design decisions: [`docs/data-model.md`](docs/data-model.md).

## Key cleaning decisions

| Problem | Decision | Why |
|---|---|---|
| Negative distances (15) | Made positive with `ABS()` | Every completed trip follows *fare = 100 + 45 × km*. All negative-distance trips match the rule exactly with the sign dropped, so the minus is a typo. |
| Ratings of 0 or 6 (34) | Set to NULL, trip kept | The intended rating is unknown, and guessing 1 or 5 would invent data. |
| Missing customer phones (32 rows) | Filled from the same person's other rows | Every customer name maps to exactly one phone number. |
| Ambiguous dates (`05-06-2025`) | Dashes read as MM-DD, slashes as DD/MM | Dashed dates never have a first part above 12; slashed dates go up to 28. |
| Exact duplicates | Deleted the second physical copy (`ctid`) | Only when every column matches, so near-duplicates are never lost. |

## Repository structure

```
haraka-rides-sql/
├── README.md
├── run_pipeline.sh                       rebuild everything from the raw CSVs
├── data/raw/
│   ├── fleet.csv                         raw fleet export (106 rows)
│   └── trips.csv                         raw bookings export (406 rows)
├── sql/
│   ├── 01_staging.sql                    Phase 1: staging schema, all-TEXT tables, \copy load
│   ├── 02_profiling.sql                  Phase 2: read-only profiling of every column
│   ├── 03_standardise_staging.sql        Phase 4a: casing, spaces, dates, money, phones, duplicates
│   ├── 04_schema.sql                     Phase 3: booking and fleet schemas, keys, constraints
│   ├── 05_load_clean_tables.sql          Phase 4b: typed load, business rules, reconciliation
│   ├── 06_analysis.sql                   Phase 5: B1-B3, F1-F3, X1-X3, S1-S3
│   └── 07_capstone_profitability.sql     vehicle profitability report
└── docs/
    ├── project-brief.md                  scenario, phases and business questions
    ├── data-quality-report.md            every issue found and how it was fixed
    ├── data-model.md                     ERD and design decisions
    └── findings.md                       results and recommendations
```

## SQL techniques used

- **Data cleaning:** `TRIM`, `INITCAP`, `UPPER`, `REGEXP_REPLACE`, `TO_DATE` with pattern detection, reusable SQL functions, `ctid`-based de-duplication
- **Data modelling:** multiple schemas, identity surrogate keys, cross-schema foreign keys, `CHECK` and `UNIQUE` constraints
- **Joins:** inner, `LEFT JOIN` with filters in `ON`, anti-joins with `LEFT JOIN … IS NULL` and `NOT EXISTS`
- **Aggregation:** `GROUP BY`, `HAVING`, `FILTER`, `MODE() WITHIN GROUP`
- **Subqueries and CTEs:** scalar, correlated, average-of-an-aggregate, and multi-CTE profitability model
- **Window functions:** `RANK()` with ties kept in top-N lists, `SUM() OVER ()` for shares of a total
- **Data validation:** load-time assertions in a `DO` block, row-count reconciliation from staging to clean tables

## How to run

Requires PostgreSQL 13 or later and `psql`. Run from the repository root:

```bash
createdb haraka
./run_pipeline.sh haraka                          # staging → clean → capstone report
psql -d haraka -f sql/06_analysis.sql             # all business questions
```

To see the profiling evidence, run it on the *raw* staging data, before script 03 cleans it:

```bash
psql -d haraka -f sql/01_staging.sql
psql -d haraka -f sql/02_profiling.sql
```

Each script can also be run on its own in DBeaver or pgAdmin, in numbered order. Script 01 uses `psql`'s `\copy`; in a GUI, import the two CSVs into the staging tables with the import wizard instead.

## Author

**Shaquille Mburu**, Data Engineer · Nairobi, Kenya
GitHub: [@ShaqMK](https://github.com/ShaqMK)
