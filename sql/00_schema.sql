-- Schema for the Amazon Last Mile Routing dataset (training set, 2018 routes)

CREATE TABLE routes (
    route_id            VARCHAR PRIMARY KEY,
    station_code        VARCHAR,        -- delivery station, e.g. DLA3
    route_date          DATE,
    departure_time_utc  TIME,
    capacity_cm3        DOUBLE,         -- van capacity
    route_score         VARCHAR         -- High / Medium / Low, as rated by Amazon
);

CREATE TABLE stops (
    route_id     VARCHAR,
    stop_id      VARCHAR,
    stop_type    VARCHAR,               -- Station or Dropoff
    zone_id      VARCHAR,               -- planning zone, e.g. P-12.3C
    lat          DOUBLE,
    lng          DOUBLE,
    visit_order  INTEGER,               -- order the driver actually visited (0 = station)
    PRIMARY KEY (route_id, stop_id)
);

CREATE TABLE packages (
    route_id        VARCHAR,
    stop_id         VARCHAR,
    package_id      VARCHAR,
    scan_status     VARCHAR,            -- DELIVERED / DELIVERY_ATTEMPTED / REJECTED
    tw_start_utc    TIMESTAMP,          -- delivery time window, if any
    tw_end_utc      TIMESTAMP,
    service_time_s  DOUBLE,             -- planned time at the stop for this package
    depth_cm        DOUBLE,
    height_cm       DOUBLE,
    width_cm        DOUBLE,
    PRIMARY KEY (route_id, stop_id, package_id)
);
