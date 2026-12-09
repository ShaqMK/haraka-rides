# Data model

Two raw exports become two clean schemas. Staging is kept apart in its own schema.

```mermaid
erDiagram
    VEHICLES ||--o{ FUEL_LOGS : "refuelled in"
    VEHICLES ||--o{ MAINTENANCE_LOGS : "serviced in"
    VEHICLES ||--o{ TRIPS : "carries (cross-schema FK)"
    CUSTOMERS ||--o{ TRIPS : books
    DRIVERS ||--o{ TRIPS : drives

    VEHICLES {
        int vehicle_id PK
        text plate_number UK "reconciliation key"
        text make
        text model
        smallint model_year
        text vehicle_type
        text status
    }
    FUEL_LOGS {
        int fuel_log_id PK
        int vehicle_id FK
        date fill_date
        numeric liters
        numeric fuel_cost_kes
        int odometer_km
        text station_name
    }
    MAINTENANCE_LOGS {
        int maintenance_log_id PK
        int vehicle_id FK
        date service_date
        text service_type
        numeric maintenance_cost_kes
        text mechanic_name
        date next_service_due
    }
    CUSTOMERS {
        int customer_id PK
        text full_name
        text phone UK
        text home_area
    }
    DRIVERS {
        int driver_id PK
        text full_name
        text phone UK
    }
    TRIPS {
        int trip_id PK
        int customer_id FK
        int driver_id FK
        int vehicle_id FK
        date trip_date
        time pickup_time
        text pickup_area
        text dropoff_area
        numeric distance_km
        text payment_method
        text status
        numeric fare_kes
        smallint customer_rating
    }
```

| Schema | Table | Rows | Grain |
|---|---|---:|---|
| `staging` | `fleet_staging` | 106 → 102 | raw fleet export, all TEXT |
| `staging` | `trips_staging` | 406 → 400 | raw bookings export, all TEXT |
| `fleet` | `vehicles` | 12 | one row per car |
| `fleet` | `fuel_logs` | 69 | one row per fill-up |
| `fleet` | `maintenance_logs` | 33 | one row per service |
| `booking` | `customers` | 29 | one row per rider |
| `booking` | `drivers` | 14 | one row per driver |
| `booking` | `trips` | 400 | one row per booking |

## Design decisions

**Why a separate staging schema?** Raw and clean data follow different rules. Staging is all TEXT, with no keys, and can be reloaded at any time. Clean tables are typed and constrained. Keeping them apart means a reload never touches a clean table, and nobody mistakes raw data for trusted data.

**Who owns vehicles?** The fleet system knows what a car *is*: its make, model, year, type and status. The bookings export repeats only the plate, make and model. So `fleet.vehicles` is the one canonical copy. The bookings copies of make and model are dropped, and each trip keeps only a `vehicle_id`.

**What is the reconciliation key?** The plate number, normalised as `UPPER(TRIM(plate))`. It is `UNIQUE` in `fleet.vehicles` and is used once, at load time, to look up `vehicle_id` for every trip, fuel log and service. The load script stops with an error if any trip plate is missing from the fleet register, so a trip is never dropped silently.

**Keys.** Customers, drivers and vehicles get surrogate identity keys, because names and phone numbers can change. `trip_id` and `log_id` come from the source systems: once exact duplicates are removed they are unique, and the business already uses them. `booking.trips.vehicle_id` is a foreign key that crosses schemas into `fleet.vehicles`.

**Customers vs drivers.** Two names, *Brian Otieno* and *Hassan Wafula*, appear as both a customer and a driver, with different phone numbers. They are different people, so riders and drivers are kept in separate tables.
