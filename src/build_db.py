"""Flatten the nested JSON files into flat tables and load them into DuckDB.

The raw files are dictionaries keyed by route ID, then stop ID, then package ID.
SQL needs flat rows, so we stream each file (they are large) and write CSVs:

  routes.csv     one row per route
  stops.csv      one row per stop, with the order the driver actually visited it
  packages.csv   one row per package

Then build data/lastmile.duckdb with three tables of the same names.

Usage:  python -m src.build_db
"""
import csv
import io
import math
from pathlib import Path

import duckdb
import ijson

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
OUT = ROOT / "data" / "processed"
DB = ROOT / "data" / "lastmile.duckdb"


class NaNToNull(io.RawIOBase):
    """The raw files contain NaN, which is not valid JSON. Replace it with null while streaming."""

    def __init__(self, path):
        self.f = open(path, "rb")
        self.carry = b""      # raw bytes held back in case 'NaN' is split across reads
        self.pending = b""    # cleaned bytes not yet handed out

    def readable(self):
        return True

    def _refill(self):
        chunk = self.f.read(1 << 20)
        data = (self.carry + chunk).replace(b"NaN", b"null")
        self.carry = b""
        if chunk:
            # hold back a trailing 'N' or 'Na': it may be the start of a 'NaN' in the next read
            for prefix in (b"Na", b"N"):
                if data.endswith(prefix):
                    data, self.carry = data[: -len(prefix)], prefix
                    break
        self.pending += data
        return bool(chunk)

    def readinto(self, buf):
        while not self.pending and self._refill():
            pass
        n = min(len(buf), len(self.pending))
        buf[:n] = self.pending[:n]
        self.pending = self.pending[n:]
        return n

    def close(self):
        self.f.close()
        super().close()


def stream(name):
    reader = io.BufferedReader(NaNToNull(RAW / name), buffer_size=1 << 20)
    return ijson.kvitems(reader, "", use_float=True)


def clean(v):
    if v is None or (isinstance(v, float) and math.isnan(v)):
        return ""
    return v


def build_csvs():
    OUT.mkdir(parents=True, exist_ok=True)

    print("Reading actual_sequences.json ...")
    order = {rid: d["actual"] for rid, d in stream("actual_sequences.json")}

    print("Writing routes.csv and stops.csv ...")
    with open(OUT / "routes.csv", "w", newline="") as fr, open(OUT / "stops.csv", "w", newline="") as fs:
        wr, ws = csv.writer(fr), csv.writer(fs)
        wr.writerow(["route_id", "station_code", "route_date", "departure_time_utc",
                     "capacity_cm3", "route_score"])
        ws.writerow(["route_id", "stop_id", "stop_type", "zone_id", "lat", "lng", "visit_order"])
        for n, (rid, r) in enumerate(stream("route_data.json"), 1):
            wr.writerow([rid, r["station_code"], r["date_YYYY_MM_DD"], r["departure_time_utc"],
                         clean(r["executor_capacity_cm3"]), r["route_score"]])
            seq = order.get(rid, {})
            for sid, s in r["stops"].items():
                ws.writerow([rid, sid, s["type"], clean(s.get("zone_id")),
                             s["lat"], s["lng"], clean(seq.get(sid))])
            if n % 1000 == 0:
                print(f"  {n:,} routes")

    print("Writing packages.csv ...")
    with open(OUT / "packages.csv", "w", newline="") as fp:
        wp = csv.writer(fp)
        wp.writerow(["route_id", "stop_id", "package_id", "scan_status", "tw_start_utc",
                     "tw_end_utc", "service_time_s", "depth_cm", "height_cm", "width_cm"])
        for n, (rid, stops) in enumerate(stream("package_data.json"), 1):
            for sid, pkgs in stops.items():
                for pid, p in pkgs.items():
                    tw, dim = p.get("time_window") or {}, p.get("dimensions") or {}
                    wp.writerow([rid, sid, pid, clean(p.get("scan_status")),
                                 clean(tw.get("start_time_utc")), clean(tw.get("end_time_utc")),
                                 clean(p.get("planned_service_time_seconds")),
                                 clean(dim.get("depth_cm")), clean(dim.get("height_cm")),
                                 clean(dim.get("width_cm"))])
            if n % 1000 == 0:
                print(f"  {n:,} routes")


def build_db():
    print(f"Building {DB.name} ...")
    DB.unlink(missing_ok=True)
    con = duckdb.connect(str(DB))
    con.execute((ROOT / "sql" / "00_schema.sql").read_text())
    for t in ["routes", "stops", "packages"]:
        con.execute(f"INSERT INTO {t} SELECT * FROM read_csv('{(OUT / f'{t}.csv').as_posix()}', header=true, nullstr='')")
        print(f"  {t:9} {con.execute(f'SELECT count(*) FROM {t}').fetchone()[0]:>10,} rows")
    con.close()


if __name__ == "__main__":
    build_csvs()
    build_db()
    print("Done.")
