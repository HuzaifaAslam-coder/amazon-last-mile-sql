-- Day 4: checks and summary.
-- These queries use the route_features table built from sql/03_route_quality.sql.

-- name: within_station_density
-- Is "dense routes score High" just about WHERE the route is (city vs suburb)?
-- Compare routes inside the same station: split each station's routes in half by
-- metres per stop, then compare the share rated High in each half.
WITH halves AS (
    SELECT station_code, route_score, metres_per_stop,
           ntile(2) OVER (PARTITION BY station_code ORDER BY metres_per_stop) AS half
    FROM route_features
)
SELECT station_code,
       count(*)                                                                   AS routes,
       round(median(metres_per_stop) FILTER (WHERE half = 1), 0)                  AS dense_half_m,
       round(median(metres_per_stop) FILTER (WHERE half = 2), 0)                  AS sparse_half_m,
       round(100.0 * avg((route_score = 'High')::INT) FILTER (WHERE half = 1), 1) AS pct_high_dense,
       round(100.0 * avg((route_score = 'High')::INT) FILTER (WHERE half = 2), 1) AS pct_high_sparse
FROM halves
GROUP BY station_code
HAVING count(*) >= 100
ORDER BY routes DESC;

-- name: within_station_summary
WITH halves AS (
    SELECT station_code, route_score,
           ntile(2) OVER (PARTITION BY station_code ORDER BY metres_per_stop) AS half
    FROM route_features
), per_station AS (
    SELECT station_code, count(*) AS routes,
           avg((route_score = 'High')::INT) FILTER (WHERE half = 1) AS dense,
           avg((route_score = 'High')::INT) FILTER (WHERE half = 2) AS sparse
    FROM halves
    GROUP BY station_code
    HAVING count(*) >= 100
)
SELECT count(*)                                              AS stations,
       count(*) FILTER (WHERE dense > sparse)                AS stations_where_dense_wins,
       round(100 * avg(dense - sparse), 1)                   AS avg_gap_pts,
       -- weighted by number of routes
       round(100 * sum((dense - sparse) * routes) / sum(routes), 1) AS weighted_gap_pts
FROM per_station;

-- name: high_share_by_consolidation
-- Parcels per stop: do routes with more consolidated stops score High more often?
SELECT band,
       round(min(pkgs_per_stop), 2)                          AS from_pkgs,
       round(max(pkgs_per_stop), 2)                          AS to_pkgs,
       count(*)                                              AS routes,
       round(100.0 * avg((route_score = 'High')::INT), 1)    AS pct_high
FROM (SELECT *, ntile(5) OVER (ORDER BY pkgs_per_stop) AS band FROM route_features)
GROUP BY band
ORDER BY band;

-- name: headline
SELECT count(*)                                AS routes,
       sum(stops)                              AS stops,
       sum(packages)                           AS packages,
       round(avg(metres_per_stop), 0)          AS avg_metres_per_stop,
       round(avg(service_hours), 2)            AS avg_service_hours,
       round(avg(van_fill_pct), 1)             AS avg_van_fill_pct
FROM route_features;
