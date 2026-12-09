# Data quality report

The issues below were found while profiling the raw files (`sql/02_profiling.sql`). The table also shows how each one was fixed (`sql/03_standardise_staging.sql`, `sql/05_load_clean_tables.sql`). Counts are for the raw files, before duplicates were removed.

## Fleet export (`fleet.csv`, 106 rows)

| Issue | Example | Count | Fix |
|---|---|---:|---|
| Exact duplicate rows | log_id 4, 21, 41, 56 loaded twice | 4 | Deleted the second physical copy (`ctid`) only where the whole row matched |
| Plate casing and spaces | `kda496f`, `' KDA496F '` | 30 spellings → 12 cars | `UPPER(TRIM())` |
| Inconsistent casing | `FUEL`, `fuel`, `TOYOTA`, `axio` | event_type: 6 spellings → 2 | `INITCAP(TRIM())` |
| Brand names broken by `INITCAP` | `CarCare Kenya` would become `Carcare Kenya` | 2 brands | Explicit mapping for those two names |
| Stray whitespace | `'  Ola Energy Langata  '` | stations, mechanics | `TRIM()` |
| Four date formats | `2025-01-18`, `25/03/2025`, `13/05/25`, `05-28-2025` | 51 of 106 not ISO | `parse_date()` → ISO `YYYY-MM-DD` |
| Currency stored as text | `KES 4,914` | fuel 19, maintenance 6 | `clean_money()` strips prefix and commas |
| Blank columns by event type | fuel rows have no `service_type` | expected | Fuel and maintenance rows split into separate tables |

Dates were not guessed. Dashed non-ISO dates must be `MM-DD-YYYY`, because the first part never goes above 12. Slashed dates must be `DD/MM`, because the first part goes up to 28.

## Bookings export (`trips.csv`, 406 rows)

| Issue | Example | Count | Fix |
|---|---|---:|---|
| Exact duplicate rows | trip_id 11, 46, 79, 91, 112, 131 | 6 | Same `ctid` method |
| Status spellings | `Complete`, `COMPLETED`, `No Show`, `no-show` | 11 → 3 | Mapped to `Completed`, `Cancelled`, `No-Show` |
| Payment spellings | `mpesa`, `M-PESA`, `card` | 10 → 3 | Mapped to `Cash`, `Card`, `M-Pesa` |
| Name casing and spaces | `'  Felix Wekesa  '`, `FELIX WEKESA` | 29 customers, 14 drivers | `INITCAP(TRIM())` |
| Phone formats | `0781747623`, `0781-747-623`, `+254781747623` | 3 formats | `+254` + last 9 digits |
| Missing phones | | customer 32, driver 29 | Filled from the same person's other rows (each name has exactly one number) |
| Area misspellings | `Soutth B`, `Kasarrani`, `Cbbd`, `Ngong  Road` | 14 variants | `clean_area()` mapping |
| Four date formats | same as fleet | 207 of 406 not ISO | `parse_date()` |
| Currency stored as text | `KES 1,320` | 107 | `clean_money()` |
| Negative distances | `-32.5` | 15 | `ABS()`: see below |
| Missing distances | blank | 11 | Left NULL |
| Ratings out of range | `0`, `6` | 34 | Set to NULL, trip kept |
| Text `'NULL'` in rating | `NULL` | 43 | Real NULL |

### Why negative distances were made positive, not deleted

Every completed trip follows one pricing rule: **fare = 100 + 45 × distance (KES)**. All 11 completed trips with a negative distance match that rule exactly once the minus sign is dropped. Their fares were charged for the positive distance, so the minus sign is a data-entry error. Deleting those trips would have removed real revenue.

### Why out-of-range ratings were set to NULL

A 0 or a 6 does not show what the customer meant, and changing it to 1 or 5 would invent an answer. The trip is real, so it stays. Only the rating is blanked, so averages are not skewed.

## Reconciliation

| Check | Result |
|---|---|
| Staging trips → `booking.trips` | 400 → 400, nothing lost |
| Staging fleet events → fuel + maintenance logs | 102 → 69 + 33, nothing lost |
| Trip plates missing from the fleet register | 0 (the load stops with an error if any appear) |
| Vehicles in fleet but never booked | 1: KDB869I, under repair |
| Vehicles booked but with no fuel log | 1: KDE169J, 19 completed trips and no fill-ups recorded |
