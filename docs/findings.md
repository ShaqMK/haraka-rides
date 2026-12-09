# Findings and recommendations

Period: January to June 2025. All figures come from `sql/06_analysis.sql` and `sql/07_capstone_profitability.sql` run on the clean tables.

## Vehicle profitability (capstone)

| Rank | Plate | Vehicle | Status | Completed trips | Revenue | Fuel | Maintenance | Net profit |
|---:|---|---|---|---:|---:|---:|---:|---:|
| 1 | KDE169J | Mazda Demio | Active | 19 | 14,999 | 0  | 11,366 | 3,633 |
| 2 | KDD156F | Nissan Advan | Active | 26 | 23,283 | 42,406 | 3,174 | −22,297 |
| 3 | KDA950K | Honda Fit | Active | 30 | 28,059 | 32,942 | 18,187 | −23,070 |
| 4 | KDB833G | Toyota Fielder | Active | 37 | 33,060 | 28,028 | 33,210 | −28,178 |
| 5 | KDB560L | Toyota Vitz | Active | 33 | 30,217 | 42,952 | 38,655 | −51,390 |
| 6 | KDC384M | Subaru Impreza | Active | 34 | 32,464 | 39,312 | 57,721 | −64,569 |
| 7 | KDD693I | Toyota Premio | Active | 23 | 19,855 | 25,116 | 72,545 | −77,806 |
| 8 | KDC598H | Nissan Note | Active | 29 | 26,464 | 36,582 | 70,895 | −81,013 |
| 9 | KDA542H | Mazda Axela | Active | 38 | 34,251 | 46,592 | 81,889 | −94,230 |
| 10 | KDE501G | Toyota Wish | Active | 17 | 13,231 | 30,030 | 77,457 | −94,256 |
| 11 | KDA496F | Toyota Axio | Active | 34 | 30,608 | 42,952 | 94,732 | −107,076 |
| 12 | KDB869I | Toyota Probox | Under Repair | 0 | 0 | 11,648 | 116,804 | −128,452 |
| | | **Fleet total** | | **320** | **286,491** | **378,560** | **676,635** | **−768,704** |

All amounts in KES.

### What the numbers say

1. **On the recorded data, only one vehicle makes money, and that result is a data gap.** KDE169J ranks first only because the fleet system has no fuel logs for it, even though it completed 19 paid trips. Had it used the fleet's average fuel spend (KES 34,415), it would sit at about −KES 30,800, in the middle of the table.
2. **Maintenance, not fuel, drives the losses.** It is 64% of all running costs. The five worst vehicles spent KES 72,000 to 117,000 each on maintenance in six months.
3. **Maintenance prices look inconsistent.** An oil change averages KES 23,737, about twice the average engine repair (KES 12,583). Single oil changes are billed at anything from KES 4,349 to 38,336. That spread suggests mislabelled service types or overbilling, and the invoices should be checked.
4. **KDB869I is the worst asset.** It is marked Under Repair, carried no trips, and has cost KES 116,804 in six services plus KES 11,648 in fuel.
5. **KDE501G (Toyota Wish) is the weakest working car.** It completed the fewest trips (17), and its costs are eight times its revenue.

### Recommendation

Make a **repair-or-retire decision on KDB869I (Toyota Probox)** now. It has cost KES 128,452 in six months without earning anything. Unless a repair quote shows it can return to service soon and cheaply, retiring or selling it is the clearest saving available. Put **KDE501G (Toyota Wish)** on a 60-day review. If its utilisation does not rise to the fleet average of about 29 completed trips, take it out of the fleet. Across the fleet, **audit the maintenance invoices** before cutting any more cars, because inconsistent service pricing is the largest controllable cost. Finally, **fix fuel logging for KDE169J** so the next profitability report compares like with like.

### Caveat

Every vehicle's fuel and maintenance costs exceed its trip revenue. That is unusual for a working ride-hailing fleet, and it may mean the bookings export does not cover every trip the cars made. Check that the export is complete before reading the absolute losses as final. The ranking *between* vehicles is less sensitive to this issue than the totals.

## Booking-side results

**Top drivers by completed trips (B1)**

| Rank | Driver | Completed trips | Revenue (KES) |
|---:|---|---:|---:|
| 1 | David Kiprotich | 30 | 25,701 |
| 2= | Diana Kamau | 28 | 26,278 |
| 2= | Hassan Wafula | 28 | 26,521 |
| 2= | Moses Kariuki | 28 | 23,744 |
| 5 | Elias Cheruiyot | 25 | 22,216 |

**Customers with no completed trip (B2):** none. All 29 customers completed at least one trip. Diana Wafula has the fewest, with 3.

**Revenue by payment method (B3)**

| Method | Completed trips | Revenue (KES) | Share |
|---|---:|---:|---:|
| Cash | 122 | 110,614 | 38.6% |
| M-Pesa | 105 | 95,508 | 33.3% |
| Card | 93 | 80,369 | 28.1% |

**Lost bookings:** 80 of 400 bookings (20%) earned nothing: 48 were cancelled and 32 were no-shows.

## Fleet-side results

- **Highest fuel spend (F1):** KDA542H (Mazda Axela), KES 46,592 for 256 litres. Fuel is billed at a flat KES 182 per litre.
- **More than 3 services (F2):** KDB869I (6 services, KES 116,804), KDA496F, KDD693I and KDC384M (4 services each).
- **Never refuelled (F3):** KDE169J. The raw export was rechecked with plate spelling ignored, and it has no fuel rows at all.
- **Above-average fuel spend (S2):** 6 of the 11 vehicles that refuel spend more than the per-vehicle average of KES 34,415.

## Cross-schema results

- **Revenue per vehicle (X2):** ranges from KES 34,251 (KDA542H) down to KES 0 for KDB869I. A `LEFT JOIN` from vehicles keeps the zero-revenue vehicle in the result.
- **Under-repair vehicles carrying trips (X3):** none. KDB869I has no bookings, which is the safe outcome.
- **Customers riding further than average (S1):** 14 of 29. The average completed trip is 17.7 km, and Diana Chebet's trips average 24.5 km.
- **Fares above their payment method's average (S3):** 158 of 320 completed trips.
