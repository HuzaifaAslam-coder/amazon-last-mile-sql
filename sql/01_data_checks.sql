-- Day 1: data checks and first look.
-- Each query starts with "-- name:" so the notebook can run them one by one.

-- name: table_sizes
SELECT 'routes' AS table_name, count(*) AS rows FROM routes
UNION ALL SELECT 'stops', count(*) FROM stops
UNION ALL SELECT 'packages', count(*) FROM packages;

-- name: missing_values
SELECT
    count(*) FILTER (WHERE zone_id IS NULL AND stop_type = 'Dropoff')  AS dropoffs_without_zone,
    count(*) FILTER (WHERE visit_order IS NULL)                         AS stops_without_order,
    (SELECT count(*) FROM packages WHERE tw_start_utc IS NULL)          AS packages_without_window,
    (SELECT count(*) FROM packages WHERE depth_cm IS NULL)              AS packages_without_size
FROM stops;

-- name: orphan_check
-- Every package should belong to a stop that exists
SELECT count(*) AS packages_without_stop
FROM packages p
LEFT JOIN stops s USING (route_id, stop_id)
WHERE s.stop_id IS NULL;

-- name: routes_by_city
-- Station codes start with D + a 2-letter city code
SELECT
    CASE substr(station_code, 2, 2)
        WHEN 'LA' THEN 'Los Angeles' WHEN 'SE' THEN 'Seattle'
        WHEN 'CH' THEN 'Chicago'     WHEN 'BO' THEN 'Boston'
        WHEN 'AU' THEN 'Austin'      ELSE 'Other' END   AS city,
    count(DISTINCT station_code)                        AS stations,
    count(*)                                            AS routes,
    min(route_date)                                     AS first_day,
    max(route_date)                                     AS last_day
FROM routes
GROUP BY city
ORDER BY routes DESC;

-- name: route_score_mix
SELECT route_score, count(*) AS routes,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS pct
FROM routes
GROUP BY route_score
ORDER BY routes DESC;

-- name: route_size
-- Typical stops and packages per route
WITH s AS (
    SELECT route_id, count(*) AS stops FROM stops WHERE stop_type = 'Dropoff' GROUP BY route_id
), p AS (
    SELECT route_id, count(*) AS packages FROM packages GROUP BY route_id
), per_route AS (
    SELECT r.route_id, coalesce(s.stops, 0) AS stops, coalesce(p.packages, 0) AS packages
    FROM routes r
    LEFT JOIN s USING (route_id)
    LEFT JOIN p USING (route_id)
)
SELECT
    round(avg(stops), 1)                        AS avg_stops,
    quantile_cont(stops, 0.5)                   AS median_stops,
    min(stops) AS min_stops, max(stops)         AS max_stops,
    round(avg(packages), 1)                     AS avg_packages,
    quantile_cont(packages, 0.5)                AS median_packages
FROM per_route;

-- name: scan_status_mix
SELECT scan_status, count(*) AS packages,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct
FROM packages
GROUP BY scan_status
ORDER BY packages DESC;
