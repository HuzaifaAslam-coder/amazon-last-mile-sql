"""Helpers to run named queries from the sql/ folder against the DuckDB database."""
import re
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
DB = ROOT / "data" / "lastmile.duckdb"
SQL = ROOT / "sql"


def connect(read_only=True):
    return duckdb.connect(str(DB), read_only=read_only)


def load_queries(filename):
    """Split a .sql file into {name: query} using '-- name: xxx' markers."""
    text = (SQL / filename).read_text()
    parts = re.split(r"^-- name:\s*(\w+)\s*$", text, flags=re.M)
    return {parts[i]: parts[i + 1].strip() for i in range(1, len(parts), 2)}


def run(con, filename, name):
    return con.execute(load_queries(filename)[name]).df()
