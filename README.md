# amazon-last-mile-sql

**What makes last-mile delivery work, and what can UK delivery teams learn from it?**

SQL analysis of 6,112 real Amazon delivery routes, 898,000 stops and 1.46 million parcels. Built with DuckDB. The questions are the ones UK parcel operators face: failed deliveries, time spent at each stop, and what a well-planned route looks like.

![Summary of findings](reports/figures/04_summary.png)

## Key findings

**Failed deliveries (0.76% of parcels, 11,046 in total)**
- **Most failures are about the address, not the parcel.** About 60% of failed parcels came from stops where nothing could be delivered: likely nobody in, or no access.
- **Big stops fail more.** Stops with 10+ parcels (flats, offices, shops) fail at 1.74%. That is 2.6 times the rate at stops with 1–3 parcels.
- **Time windows are risky.** Parcels with a customer time window fail at 2–3%, against 0.62% without. They are 8% of parcels but cause about 25% of failures.
- **The end of the route fails most.** The last 10% of stops fail at 1.29%, double the middle of the route. Weekends are worse than weekdays.
- **Station matters more than city.** Failure rates range from 0.16% to 1.91% across stations, a 12 times spread.

**Route quality**
- **Dense routes are rated High.** Routes with stops 67–144 m apart are rated High 76% of the time, against 27% for stops 225–638 m apart.
- **This holds inside each station.** In 14 of 16 stations, the denser half of routes has more High scores (average gap 22 points). So it is not only a city vs suburb effect.
- **Consolidated stops score better.** Routes with 1.9+ parcels per stop are High 69% of the time, against 28% for 1.2–1.4.
- **Zone discipline is not the difference.** High and Medium routes re-visit zones equally rarely (0.84 times per route).

**Time at each stop**
- A single-parcel stop takes a median of 1 minute. A stop with 10+ parcels takes 11 minutes, and 1 in 10 take over 25 minutes.
- But big stops are **28% faster per parcel** (58 s vs 81 s).

## What this means for UK last-mile delivery

1. **Fix access, not just routes.** Most failures happen when nobody can receive the parcel. Safe places, parcel lockers and pick-up points tackle the main cause.
2. **Make big stops work.** Flats and offices save time per parcel but fail most often. Concierge drop points, building access codes and communal lockers would keep the saving and cut the failures.
3. **Plan business stops earlier.** Failures rise at the end of the route and at weekends, when offices and shops may be closed.
4. **Be careful with tight time windows.** They help customers but fail 3–4 times more often. Wider windows or a clear second-attempt plan would reduce repeat trips.
5. **Learn from the best stations.** The 12 times spread in failure rates means local practice matters. Comparing top and bottom depots is a cheap place to start.
6. **Kerbside time is the hidden cost.** Planned stop time averages 4.5 hours per route. London studies have found that walking from the van takes most of a parcel driver's round ([Allen et al., 2018](https://eprints.soton.ac.uk/412991/)), so stop time matters as much as driving distance.

## Why a UK angle

There is no public UK dataset of delivery routes at this level of detail. The Amazon dataset is the largest open one, so this project uses it to answer UK questions.

## Data

[2021 Amazon Last Mile Routing Research Challenge](https://registry.opendata.aws/amazon-last-mile-challenges/) (training set). Routes from Los Angeles, Seattle, Chicago, Boston and Austin, July–August 2018. Route and package IDs are randomised and locations are obscured. Licence: CC BY-NC 4.0.

Citation: Merchán, D. et al. (2022). 2021 Amazon Last Mile Routing Research Challenge: Data Set. *Transportation Science*.

## Method

The raw data is three nested JSON files (about 1.5 million packages). `src/build_db.py` streams them into three flat tables in DuckDB: `routes`, `stops` and `packages`. All analysis is in SQL.

| Step | SQL file | What it does |
|---|---|---|
| 1 | `01_data_checks.sql` | Row counts, missing values, orphan checks, routes by city and score |
| 2 | `02_failed_deliveries.sql` | Failure rate by city, station, stop size, time window, package size, point in route, weekday |
| 3 | `03_route_quality.sql` | One row per route: zone re-visits, distance between stops, stop time, van fill. High vs Medium vs Low |
| 4 | `04_summary.sql` | Within-station check, parcels per stop, summary chart |

**SQL techniques used:** CTEs, window functions (`LAG`, `ntile`, `max() OVER`, `sum() OVER`), `FILTER` clauses, `CASE` banding, percentiles, haversine distance in SQL, and multi-table joins.

**Example: counting zone re-visits with `LAG`**
```sql
SELECT route_id,
       count(DISTINCT zone_id)                       AS zones,
       count(*) FILTER (WHERE zone_id <> prev_zone)  AS zone_changes
FROM (
    SELECT route_id, zone_id,
           lag(zone_id) OVER (PARTITION BY route_id ORDER BY visit_order) AS prev_zone
    FROM stops
    WHERE stop_type = 'Dropoff' AND zone_id IS NOT NULL
)
GROUP BY route_id;
-- zone re-visits = zone_changes - (zones - 1)
```

## More charts

| | |
|---|---|
| ![Failed deliveries](reports/figures/02_failed_deliveries.png) | ![Route quality](reports/figures/03_route_quality.png) |

## Run it

```bash
git clone https://github.com/HuzaifaAslam-coder/amazon-last-mile-sql.git
cd amazon-last-mile-sql
python -m venv .venv
.venv\Scripts\activate          # Windows  (source .venv/bin/activate on Mac/Linux)
pip install -r requirements.txt
python -m src.download          # 3 files from a public S3 bucket, no account needed
python -m src.build_db          # builds data/lastmile.duckdb (a few minutes)
jupyter notebook                # run notebooks 01 to 04 in order
```

## Project structure

```
src/download.py            download from the public S3 bucket
src/build_db.py            stream nested JSON into flat tables, load into DuckDB
src/db.py                  run named queries from sql/
sql/00_schema.sql          table definitions
sql/01_data_checks.sql
sql/02_failed_deliveries.sql
sql/03_route_quality.sql
sql/04_summary.sql
notebooks/                 one notebook per step
reports/figures/           charts
```

## Limitations

- US data from 2018. UK cities have different housing, parking and access rules.
- Amazon does not publish how route scores are set. Findings about scores are associations, not causes.
- Stop time is **planned** time, not measured time.
- Travel times were not used, so distances are straight-line between stops.
- Locations are obscured, so the analysis cannot map routes to real neighbourhoods.

## Author

Huzaifa Aslam · MSc Data Science, University of Chester · [GitHub](https://github.com/HuzaifaAslam-coder)

Independent project using public data only. Not affiliated with or endorsed by Amazon.

## Licence

Code: MIT. Data: CC BY-NC 4.0 (Amazon Last Mile Routing Research Challenge).
