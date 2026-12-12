"""Paths and the DuckDB connection shared by every pipeline step."""
from __future__ import annotations

import os
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "data" / "raw" / "ddl"
EXTERNAL = ROOT / "data" / "external"
TMP = ROOT / "data" / "tmp"
SQL = ROOT / "sql"

# WJGS_SCOPE=pilot keeps a one- or two-state trial run apart from the full 81M-row build.
SCOPE = os.environ.get("WJGS_SCOPE", "full")


def _path(env: str, default: Path) -> Path:
    """A folder, overridable by an environment variable (pipeline/transform.py sets them for the fixture and dbt)."""
    value = os.environ.get(env)
    return Path(value) if value else default


# PARQUET holds the typed source tables from load.py. DERIVED holds what dbt builds from them (maps/ and fact_case/);
# it is the same folder unless WJGS_OUT says otherwise, as it does for the fixture.
PARQUET = _path("WJGS_RAW", ROOT / "data" / ("parquet" if SCOPE == "full" else f"parquet_{SCOPE}"))
DERIVED = _path("WJGS_OUT", PARQUET)
MAPS = DERIVED / "maps"
MART = _path("WJGS_MART", ROOT / "data" / ("mart" if SCOPE == "full" else f"mart_{SCOPE}"))
OUTPUTS = _path("WJGS_OUTPUTS", ROOT / ("outputs" if SCOPE == "full" else f"outputs_{SCOPE}"))
CHARTS = OUTPUTS / "charts"

YEARS = range(2010, 2019)

LIVE_DASHBOARD = "https://where-justice-gets-stuck.streamlit.app/"
# The always-on static copy (pipeline/build_site.py), served by GitHub Pages from the gh-pages branch.
STATIC_SITE = "https://ritik650.github.io/where-justice-gets-stuck/"
REPOSITORY = "https://github.com/Ritik650/where-justice-gets-stuck"


def connect(memory_limit: str | None = None, threads: int | None = None):
    # A smaller machine can lower the defaults without editing code, e.g. WJGS_MEMORY_LIMIT=6GB WJGS_MAX_TEMP=3GB.
    # A caller's explicit values still win: model.py needs exactly one thread for a repeatable sample.
    memory_limit = memory_limit or os.environ.get("WJGS_MEMORY_LIMIT", "10GB")
    threads = threads or int(os.environ.get("WJGS_THREADS", "12"))
    max_temp = os.environ.get("WJGS_MAX_TEMP", "6GB")
    TMP.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect()
    con.execute(f"SET memory_limit='{memory_limit}'")
    con.execute(f"SET threads={threads}")
    con.execute(f"SET temp_directory='{TMP.as_posix()}'")
    con.execute(f"SET max_temp_directory_size='{max_temp}'")  # the disk is small; fail rather than fill it
    con.execute("SET preserve_insertion_order=false")
    return con


def pq(name: str) -> str:
    """Path for read_parquet(), with forward slashes so DuckDB accepts it on Windows."""
    return (PARQUET / name).as_posix()


def built(name: str) -> str:
    """Path for read_parquet() of a table dbt builds: maps/... or fact_case."""
    return (DERIVED / name).as_posix()


# fct_case is written by dbt as Parquet partitioned by filing year: fact_case/year=2010/... year=2018/.
# The year comes back from the folder name, so its type is pinned to the SMALLINT the source column has.
FACT_CASE = "read_parquet('{}', hive_partitioning = true, hive_types = {{'year': SMALLINT}})"


def fact_case_sql() -> str:
    return FACT_CASE.format(built("fact_case/*/*.parquet"))
