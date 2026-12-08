-- Day 2: failed deliveries.
-- A package "fails" if its scan status is not DELIVERED
-- (DELIVERY_ATTEMPTED or REJECTED). In the UK this means a second trip
-- and a "sorry we missed you" card.

-- name: overall
SELECT
    count(*)                                              AS packages,
    count(*) FILTER (WHERE scan_status <> 'DELIVERED')    AS failed,
    round(100.0 * avg((scan_status <> 'DELIVERED')::INT), 2) AS fail_pct,
    count(DISTINCT route_id) FILTER (WHERE scan_status <> 'DELIVERED') AS routes_with_a_failure,
    (SELECT count(*) FROM routes)                         AS routes
FROM packages;

-- name: failures_per_route
-- How are failures spread across routes? A few bad routes, or a little on every route?
WITH per_route AS (
    SELECT route_id, count(*) FILTER (WHERE scan_status <> 'DELIVERED') AS failed
    FROM packages
    GROUP BY route_id
)
SELECT
    CASE WHEN failed = 0 THEN '0'
         WHEN failed <= 2 THEN '1-2'
         WHEN failed <= 5 THEN '3-5'
         WHEN failed <= 10 THEN '6-10'
         ELSE '11+' END                       AS failed_packages,
    count(*)                                  AS routes,
    round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS pct_routes,
    sum(failed)                               AS total_failed,
    round(100.0 * sum(failed) / sum(sum(failed)) OVER (), 1) AS pct_of_all_failures
FROM per_route
GROUP BY failed_packages
ORDER BY min(failed);

-- name: by_city
WITH r AS (
    SELECT route_id,
           CASE substr(station_code, 2, 2)
               WHEN 'LA' THEN 'Los Angeles' WHEN 'SE' THEN 'Seattle'
               WHEN 'CH' THEN 'Chicago'     WHEN 'BO' THEN 'Boston'
               WHEN 'AU' THEN 'Austin' END AS city
    FROM routes
)
SELECT city,
       count(DISTINCT p.route_id)                                AS routes,
       count(*)                                                  AS packages,
       count(*) FILTER (WHERE scan_status <> 'DELIVERED')        AS failed,
       round(100.0 * avg((scan_status <> 'DELIVERED')::INT), 2)  AS fail_pct
FROM packages p
JOIN r USING (route_id)
GROUP BY city
ORDER BY fail_pct DESC;

-- name: by_station
SELECT r.station_code,
       count(DISTINCT p.route_id)                                AS routes,
       count(*)                                                  AS packages,
       round(100.0 * avg((scan_status <> 'DELIVERED')::INT), 2)  AS fail_pct
FROM packages p
JOIN routes r USING (route_id)
GROUP BY r.station_code
ORDER BY fail_pct DESC;

-- name: by_time_window
-- Do packages with a customer time window fail more often?
SELECT
    CASE WHEN tw_start_utc IS NULL THEN 'No time window'
         WHEN date_diff('minute', tw_start_utc, tw_end_utc) <= 240 THEN 'Window up to 4h'
         WHEN date_diff('minute', tw_start_utc, tw_end_utc) <= 480 THEN 'Window 4-8h'
         ELSE 'Window over 8h' END                               AS time_window,
    count(*)                                                     AS packages,
    round(100.0 * avg((scan_status <> 'DELIVERED')::INT), 2)     AS fail_pct
FROM packages
GROUP BY time_window
ORDER BY packages DESC;

-- name: by_stop_size
-- Stops with many packages are usually flats, offices or shops.
WITH stop_pk AS (
    SELECT route_id, stop_id, count(*) AS pkgs,
           count(*) FILTER (WHERE scan_status <> 'DELIVERED') AS failed
    FROM packages
    GROUP BY route_id, stop_id
)
SELECT
    CASE WHEN pkgs = 1 THEN '1'
         WHEN pkgs <= 3 THEN '2-3'
         WHEN pkgs <= 9 THEN '4-9'
         ELSE '10+' END                             AS packages_at_stop,
    count(*)                                        AS stops,
    sum(pkgs)                                       AS packages,
    round(100.0 * sum(failed) / sum(pkgs), 2)       AS fail_pct,
    round(100.0 * avg((failed > 0)::INT), 2)        AS pct_stops_with_a_failure,
    round(100.0 * avg((failed = pkgs)::INT), 2)     AS pct_stops_fully_failed
FROM stop_pk
GROUP BY packages_at_stop
ORDER BY min(pkgs);

-- name: whole_stop_failures
-- When a stop fails, does the whole stop fail (nobody in, no access) or just one package?
WITH stop_pk AS (
    SELECT route_id, stop_id, count(*) AS pkgs,
           count(*) FILTER (WHERE scan_status <> 'DELIVERED') AS failed
    FROM packages
    GROUP BY route_id, stop_id
    HAVING count(*) > 1
)
SELECT
    CASE WHEN failed = pkgs THEN 'All packages failed'
         ELSE 'Some packages failed' END            AS pattern,
    count(*)                                        AS stops,
    sum(failed)                                     AS failed_packages,
    round(100.0 * sum(failed) / sum(sum(failed)) OVER (), 1) AS pct_of_failed_packages
FROM stop_pk
WHERE failed > 0
GROUP BY pattern;

-- name: by_route_progress
-- Window function: where in the route was the stop? 1 = first 10% of stops, 10 = last 10%.
WITH s AS (
    SELECT route_id, stop_id,
           ceil(10.0 * visit_order / max(visit_order) OVER (PARTITION BY route_id)) AS progress_decile
    FROM stops
    WHERE stop_type = 'Dropoff'
)
SELECT s.progress_decile::INT                                  AS progress_decile,
       count(*)                                                AS packages,
       round(100.0 * avg((p.scan_status <> 'DELIVERED')::INT), 2) AS fail_pct
FROM packages p
JOIN s USING (route_id, stop_id)
GROUP BY progress_decile
ORDER BY progress_decile;

-- name: by_package_size
-- Package volume in litres, split into five equal-sized groups.
WITH v AS (
    SELECT scan_status, depth_cm * height_cm * width_cm / 1000.0 AS litres
    FROM packages
), q AS (
    SELECT *, ntile(5) OVER (ORDER BY litres) AS size_band FROM v
)
SELECT size_band,
       round(min(litres), 1)                                    AS min_litres,
       round(max(litres), 1)                                    AS max_litres,
       count(*)                                                 AS packages,
       round(100.0 * avg((scan_status <> 'DELIVERED')::INT), 2) AS fail_pct
FROM q
GROUP BY size_band
ORDER BY size_band;

-- name: by_weekday
SELECT dayname(r.route_date)                                    AS weekday,
       isodow(r.route_date)                                     AS day_no,
       count(DISTINCT r.route_id)                               AS routes,
       round(100.0 * avg((p.scan_status <> 'DELIVERED')::INT), 2) AS fail_pct
FROM packages p
JOIN routes r USING (route_id)
GROUP BY weekday, day_no
ORDER BY day_no;

-- name: by_score
-- Do routes rated High have fewer failures?
SELECT r.route_score,
       count(DISTINCT r.route_id)                               AS routes,
       round(100.0 * avg((p.scan_status <> 'DELIVERED')::INT), 2) AS fail_pct
FROM packages p
JOIN routes r USING (route_id)
GROUP BY r.route_score
ORDER BY fail_pct;
