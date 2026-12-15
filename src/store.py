"""SQLite storage for jobs, applications and your daily to-do list."""
import sqlite3
from datetime import date, timedelta
from pathlib import Path

DB_PATH = Path(__file__).resolve().parent.parent / "data" / "jobs.db"

SCHEMA = """
CREATE TABLE IF NOT EXISTS jobs (
    id          TEXT PRIMARY KEY,
    source      TEXT,
    title       TEXT,
    company     TEXT,
    location    TEXT,
    url         TEXT,
    salary      TEXT,
    posted      TEXT,
    score       REAL,
    matched     TEXT,
    found_on    TEXT,
    status      TEXT DEFAULT 'new',     -- new / applied / interview / offer / rejected / skipped
    applied_on  TEXT,
    notes       TEXT DEFAULT '',
    followed_up TEXT
);
CREATE TABLE IF NOT EXISTS todos (
    id       INTEGER PRIMARY KEY AUTOINCREMENT,
    task     TEXT,
    day      TEXT,
    done     INTEGER DEFAULT 0
);
"""


def connect():
    DB_PATH.parent.mkdir(exist_ok=True)
    con = sqlite3.connect(DB_PATH)
    con.row_factory = sqlite3.Row
    con.executescript(SCHEMA)
    cols = {r[1] for r in con.execute("PRAGMA table_info(jobs)")}
    if "followed_up" not in cols:                       # upgrade older databases
        con.execute("ALTER TABLE jobs ADD COLUMN followed_up TEXT")
    return con


# ---------- jobs ----------

def save_new_jobs(con, jobs):
    """Insert jobs not seen before. Returns the jobs that belong in today's pack:
    brand-new ones, plus ones first found earlier today that you haven't acted on yet
    (so running the agent twice in one day doesn't give you an empty pack)."""
    today = date.today().isoformat()
    out = []
    for j in jobs:
        cur = con.execute(
            """INSERT OR IGNORE INTO jobs
               (id, source, title, company, location, url, salary, posted, score, matched, found_on)
               VALUES (?,?,?,?,?,?,?,?,?,?,?)""",
            (j["id"], j["source"], j["title"], j["company"], j["location"], j["url"],
             j["salary"], j["posted"], j["score"], j["matched"], today),
        )
        if cur.rowcount:
            out.append(j)
            continue
        row = con.execute("SELECT found_on, status FROM jobs WHERE id=?", (j["id"],)).fetchone()
        if row and row["found_on"] == today and row["status"] == "new":
            out.append(j)
    con.commit()
    return out


def add_manual_application(con, company, title, url="", source="manual", notes=""):
    """For jobs you applied to yourself (Indeed, LinkedIn, etc.)."""
    today = date.today().isoformat()
    job_id = f"manual-{company}-{title}-{today}".lower().replace(" ", "-")
    con.execute(
        """INSERT OR REPLACE INTO jobs
           (id, source, title, company, url, found_on, status, applied_on, notes, score)
           VALUES (?,?,?,?,?,?,?,?,?,?)""",
        (job_id, source, title, company, url, today, "applied", today, notes, None),
    )
    con.commit()
    return job_id


def set_status(con, job_id, status):
    applied_on = date.today().isoformat() if status == "applied" else None
    if applied_on:
        con.execute("UPDATE jobs SET status=?, applied_on=? WHERE id=?", (status, applied_on, job_id))
    else:
        con.execute("UPDATE jobs SET status=? WHERE id=?", (status, job_id))
    con.commit()


def applications(con):
    return con.execute(
        "SELECT * FROM jobs WHERE status NOT IN ('new','skipped') ORDER BY applied_on DESC"
    ).fetchall()


def follow_ups_due(con, days):
    cutoff = (date.today() - timedelta(days=days)).isoformat()
    return con.execute(
        """SELECT * FROM jobs WHERE status='applied' AND applied_on <= ?
           AND followed_up IS NULL ORDER BY applied_on""",
        (cutoff,),
    ).fetchall()


def mark_followed_up(con, job_id):
    con.execute("UPDATE jobs SET followed_up=? WHERE id=?", (date.today().isoformat(), job_id))
    con.commit()


def weekly_stats(con, days=7):
    """What happened in the last `days` days, and which sources lead to interviews."""
    since = (date.today() - timedelta(days=days)).isoformat()
    total = con.execute("SELECT COUNT(*) FROM jobs WHERE applied_on >= ?", (since,)).fetchone()[0]
    by_status = con.execute(
        "SELECT status, COUNT(*) n FROM jobs WHERE applied_on IS NOT NULL GROUP BY status"
    ).fetchall()
    by_source = con.execute(
        """SELECT source, COUNT(*) applied,
                  SUM(status IN ('interview','offer')) interviews
           FROM jobs WHERE applied_on IS NOT NULL GROUP BY source ORDER BY interviews DESC, applied DESC"""
    ).fetchall()
    return {"applied_this_week": total, "by_status": by_status, "by_source": by_source}


def applied_today(con):
    return con.execute(
        "SELECT COUNT(*) FROM jobs WHERE applied_on=?", (date.today().isoformat(),)
    ).fetchone()[0]


# ---------- to-do list ----------

def add_todo(con, task, day=None):
    con.execute("INSERT INTO todos (task, day) VALUES (?, ?)", (task, day or date.today().isoformat()))
    con.commit()


def todos_for(con, day=None):
    return con.execute(
        "SELECT * FROM todos WHERE day=? ORDER BY id", (day or date.today().isoformat(),)
    ).fetchall()


def carry_over_todos(con):
    """Move unfinished tasks from earlier days to today."""
    today = date.today().isoformat()
    con.execute("UPDATE todos SET day=? WHERE done=0 AND day<?", (today, today))
    con.commit()


def mark_todo_done(con, todo_id):
    con.execute("UPDATE todos SET done=1 WHERE id=?", (todo_id,))
    con.commit()
