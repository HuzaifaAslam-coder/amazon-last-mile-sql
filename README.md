# amazon-last-mile-sql

**What makes last-mile delivery work, and what can UK delivery teams learn from it?**

SQL analysis of 6,112 real Amazon delivery routes. Built with DuckDB. The questions are the ones UK parcel operators face: failed deliveries, time spent at each stop, and how well routes are planned in dense cities.

## Why a UK angle
There is no public UK dataset of delivery routes at this level of detail. The Amazon dataset is the largest open one, so this project uses it to answer UK questions. London studies have found that walking from the van takes up most of a parcel driver's round, so time at each stop and failed deliveries matter as much as driving distance.

> Work in progress. Day 3 of 4: route quality and time at each stop.

## Data
[2021 Amazon Last Mile Routing Research Challenge](https://registry.opendata.aws/amazon-last-mile-challenges/) (training set). 2018 routes from Los Angeles, Seattle, Chicago, Boston and Austin. Public data. Route and package IDs are randomised and locations are obscured. Licence: CC BY-NC 4.0.

Citation: Merchán, D. et al. (2022). 2021 Amazon Last Mile Routing Research Challenge: Data Set. *Transportation Science*.

## Plan
| Day | Work |
|---|---|
| 1 | Download, flatten nested JSON into tables, load into DuckDB, data checks |
| 2 | Failed deliveries: where and why packages are not delivered |
| 3 | Route quality and time at each stop: what high-score routes do differently (window functions) |
| 4 | Charts, findings, and what this means for UK last-mile delivery |

## Run
```bash
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
python -m src.download      # about 3 files from a public S3 bucket
python -m src.build_db      # builds data/lastmile.duckdb
jupyter notebook
```

## Structure
```
src/download.py          download from the public S3 bucket
src/build_db.py          stream nested JSON into flat tables, load into DuckDB
src/db.py                run named queries from sql/
sql/00_schema.sql        table definitions
sql/01_data_checks.sql   Day 1 queries
sql/02_failed_deliveries.sql  Day 2 queries
sql/03_route_quality.sql      Day 3 queries
notebooks/               one notebook per day
```

## Note
Independent project using public data only. Not affiliated with or endorsed by Amazon.
