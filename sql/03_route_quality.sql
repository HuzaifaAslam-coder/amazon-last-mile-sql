-- Day 3: route quality and time at each stop.
-- What do routes rated High do differently from Medium and Low ones?
-- And how much time is planned at each stop (a proxy for kerbside and walking time)?

-- name: route_features
-- One row per route. Built step by step with CTEs and window functions.
WITH ordered AS (
    -- drop-off stops in the order the driver actually visited them
    SELECT route_id, stop_id, zone_id, lat, lng, visit_order,
           lag(zone_id) OVER w AS prev_zone,
           lag(lat)     OVER w AS prev_lat,
           lag(lng)     OVER w AS prev_lng
    FROM stops
    WHERE stop_type = 'Dropoff'
    WINDOW w AS (PARTITION BY route_id ORDER BY visit_order)
), legs AS (
    SELECT *,
           -- straight-line distance from the previous stop (haversine, km)
           2 * 6371 * asin(sqrt(
               pow(sin(radians(lat - prev_lat) / 2), 2) +
               cos(radians(prev_lat)) * cos(radians(lat)) *
               pow(sin(radians(lng - prev_lng) / 2), 2))) AS leg_km
    FROM ordered
), zone_moves AS (
    -- zone changes, ignoring stops with no zone
    SELECT route_id,
           count(DISTINCT zone_id)                                       AS zones,
           count(*) FILTER (WHERE zone_id <> prev_zone_nn)               AS zone_changes
    FROM (
        SELECT route_id, zone_id,
               lag(zone_id) OVER (PARTITION BY route_id ORDER BY visit_order) AS prev_zone_nn
        FROM stops
        WHERE stop_type = 'Dropoff' AND zone_id IS NOT NULL
    )
    GROUP BY route_id
), stop_level AS (
    SELECT route_id, stop_id,
           count(*)                                          AS pkgs,
           sum(service_time_s)                               AS service_s,
           sum(depth_cm * height_cm * width_cm)              AS volume_cm3,
           count(*) FILTER (WHERE scan_status <> 'DELIVERED') AS failed,
           count(*) FILTER (WHERE tw_start_utc IS NOT NULL)  AS with_window
    FROM packages
    GROUP BY route_id, stop_id
), pkg AS (
    SELECT route_id,
           sum(pkgs)                    AS packages,
           sum(service_s) / 3600.0      AS service_hours,
           sum(volume_cm3)              AS volume_cm3,
           sum(failed)                  AS failed,
           sum(with_window)             AS with_window
    FROM stop_level
    GROUP BY route_id
), leg_totals AS (
    SELECT route_id, count(*) AS stops, sum(leg_km) AS km
    FROM legs
    GROUP BY route_id
)
SELECT r.route_id, r.station_code, r.route_score,
       l.stops,
       p.packages,
       round(p.packages / l.stops, 2)                     AS pkgs_per_stop,
       z.zones,
       z.zone_changes,
       -- every zone needs at least (zones - 1) changes; anything above that is a re-visit
       z.zone_changes - (z.zones - 1)                     AS zone_revisits,
       round(l.km, 1)                                     AS stop_to_stop_km,
       round(1000 * l.km / l.stops, 0)                    AS metres_per_stop,
       round(p.service_hours, 2)                          AS service_hours,
       round(100.0 * p.volume_cm3 / r.capacity_cm3, 1)    AS van_fill_pct,
       round(100.0 * p.failed / p.packages, 2)            AS fail_pct,
       round(100.0 * p.with_window / p.packages, 1)       AS window_pct
FROM leg_totals l
JOIN routes r     USING (route_id)
JOIN pkg p        USING (route_id)
JOIN zone_moves z USING (route_id);

-- name: by_score
-- Average route features for High, Medium and Low routes
SELECT route_score,
       count(*)                          AS routes,
       round(avg(stops), 1)              AS stops,
       round(avg(packages), 1)           AS packages,
       round(avg(zones), 1)              AS zones,
       round(avg(zone_revisits), 2)      AS zone_revisits,
       round(median(zone_revisits), 1)   AS median_revisits,
       round(avg(metres_per_stop), 0)    AS metres_per_stop,
       round(avg(service_hours), 2)      AS service_hours,
       round(avg(van_fill_pct), 1)       AS van_fill_pct,
       round(avg(fail_pct), 2)           AS fail_pct
FROM route_features
GROUP BY route_score
ORDER BY CASE route_score WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- name: high_share_by_revisits
-- The key test: as drivers re-visit more zones, does the chance of a High score fall?
SELECT
    CASE WHEN zone_revisits = 0 THEN '0'
         WHEN zone_revisits <= 2 THEN '1-2'
         WHEN zone_revisits <= 5 THEN '3-5'
         WHEN zone_revisits <= 10 THEN '6-10'
         ELSE '11+' END                                             AS zone_revisits,
    count(*)                                                        AS routes,
    round(100.0 * avg((route_score = 'High')::INT), 1)              AS pct_high,
    round(100.0 * avg((route_score = 'Low')::INT), 1)               AS pct_low
FROM route_features
GROUP BY 1
ORDER BY min(route_features.zone_revisits);

-- name: high_share_by_distance
-- Same test for distance between stops, in five equal-sized groups
SELECT band,
       min(metres_per_stop)                                         AS from_m,
       max(metres_per_stop)                                         AS to_m,
       count(*)                                                     AS routes,
       round(100.0 * avg((route_score = 'High')::INT), 1)           AS pct_high
FROM (SELECT *, ntile(5) OVER (ORDER BY metres_per_stop) AS band FROM route_features)
GROUP BY band
ORDER BY band;

-- name: service_time_by_stop_size
-- Planned time at each stop. Bigger stops (flats, offices) take longer, but how much per package?
WITH stop_level AS (
    SELECT route_id, stop_id, count(*) AS pkgs, sum(service_time_s) AS service_s
    FROM packages
    GROUP BY route_id, stop_id
)
SELECT
    CASE WHEN pkgs = 1 THEN '1'
         WHEN pkgs <= 3 THEN '2-3'
         WHEN pkgs <= 9 THEN '4-9'
         ELSE '10+' END                                      AS packages_at_stop,
    count(*)                                                 AS stops,
    round(median(service_s) / 60, 1)                         AS median_min_per_stop,
    round(quantile_cont(service_s, 0.9) / 60, 1)             AS p90_min_per_stop,
    round(sum(service_s) / sum(pkgs), 0)                     AS sec_per_package
FROM stop_level
GROUP BY 1
ORDER BY min(pkgs);

-- name: service_time_by_city
WITH stop_level AS (
    SELECT route_id, stop_id, sum(service_time_s) AS service_s
    FROM packages
    GROUP BY route_id, stop_id
)
SELECT CASE substr(r.station_code, 2, 2)
           WHEN 'LA' THEN 'Los Angeles' WHEN 'SE' THEN 'Seattle'
           WHEN 'CH' THEN 'Chicago'     WHEN 'BO' THEN 'Boston'
           WHEN 'AU' THEN 'Austin' END                       AS city,
       count(*)                                              AS stops,
       round(median(s.service_s) / 60, 1)                    AS median_min_per_stop,
       round(quantile_cont(s.service_s, 0.9) / 60, 1)        AS p90_min_per_stop,
       round(100.0 * avg((s.service_s > 600)::INT), 1)       AS pct_stops_over_10_min
FROM stop_level s
JOIN routes r USING (route_id)
GROUP BY city
ORDER BY median_min_per_stop DESC;

-- name: service_share_of_day
-- How much of a route is planned time standing at stops?
SELECT route_score,
       round(avg(service_hours), 2)                          AS avg_service_hours,
       round(median(service_hours), 2)                       AS median_service_hours
FROM route_features
GROUP BY route_score
ORDER BY CASE route_score WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;
