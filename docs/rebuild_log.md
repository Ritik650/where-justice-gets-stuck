# Rebuild from raw data, 17 November 2026

Before adding the delay-risk model, the whole existing pipeline was re-run from the raw DDL archive on a clean clone,
with the pinned environment (`requirements.txt`, compiled by uv from `requirements.in`: Python 3.13, DuckDB 2.0.0,
pandas 2.3.3, scikit-learn 1.9.1, LightGBM 4.7.0, lifelines 0.30.3, Streamlit 1.67.0). This records how long each step
took and what did not reproduce.

Machine: Windows 11 laptop, 16 logical cores, 16 GB RAM, about 12 GB of free disk at the start.

## Runtime

| Step | Time | Notes |
|---|---|---|
| `download_ddl.py` | 32.9 min | Read 4.6 GB of the 5.13 GB stream at about 2.3 MB/s, stopping once every needed table was saved (5 members, 2.0 GB kept) |
| `load.py` | 5.7 min | 80,935,944 case rows and 76,811,357 act rows; every table's Parquet row count equals its CSV row count |
| `standardize.py` | 7.6 min | `fact_case` row counts equal the source in every year |
| `analysis.py` | 2.7 min | |
| `model.py` | 1.8 min | |
| `quality.py` | 2.7 min | 48 rules |
| `export_maps`, `findings`, `scorecard`, `recalc_excel`, `brief`, `write_readme` | 0.7 min | |
| **Total after download** | **21.1 min** | |

Source files, sizes and SHA-256 hashes: [data/MANIFEST.md](../data/MANIFEST.md).

## What reproduced

37 of the 42 files in `data/mart` reproduce: 16 are byte-identical, and 21 more match the committed ones exactly in
content, differing only in row order because DuckDB does not preserve insertion order in this pipeline. They include
every survival curve, every stage and district table, the coverage checks and all 48 data-quality rule results. The
other five are explained below. Every number in the README's findings table is unchanged except one sentence of the
Cox model's.

## What did not, and why

| What changed | Cause | What was done |
|---|---|---|
| Cox hazard ratios moved by sampling noise (Bihar 0.428 to 0.424, concordance 0.7046 to 0.7045); the README sentence now names Odisha before Bihar and says 23% where it said 21% | `model.py` draws its 3 lakh cases with DuckDB's seeded reservoir sample, which repeats on one DuckDB version but not across versions. `fact_case` deliberately has no case ID, so there is no stable key to hash on instead | Documented here; the outputs regenerated with the pinned DuckDB are committed, so the repository matches what the pinned environment produces. The project already reports that a second seed moves the ratios by about 1% |
| Example records in `issue_log.csv` | The same reservoir sampling | None needed: they are illustrations |
| `state_acts`: the twelfth act differed in two states | Ties at the twelve-act cut-off were broken arbitrarily: in Dadra and Nagar Haveli two acts had 5 open cases each, and in Meghalaya two had 105 | Fixed: ties now go to the act with more cases, then by name (`pipeline/analysis.py`), so the table is the same on every run |
| Charts, the brief and the workbook are byte-different | New library versions render and timestamp files differently | Regenerated and committed |

## Problems found on the way

- **The disk filled faster than the data.** With other applications open, DuckDB's 10 GB memory limit pushed Windows
  to grow its page file from 13 GB to 19 GB, eating free disk while the pipeline also spilled to it. `pipeline/common.py`
  now reads optional `WJGS_MEMORY_LIMIT`, `WJGS_THREADS` and `WJGS_MAX_TEMP` overrides (the defaults are unchanged, and
  a caller's explicit values, such as `model.py`'s single thread, still win). This rebuild used 8 GB and a 3 GB spill cap.
- **Raw archives deleted after loading.** The 1.4 GB case archive and the 0.57 GB acts archive were hashed, then
  deleted once their Parquet row counts matched the CSVs. `data/manifest.json` keeps their hashes, so a fresh download
  can be checked against them.
- **One lint finding** in `pipeline/brief.py` (a variable named `l`) was renamed when ruff was added to CI.

---

# Rebuild after moving the transform to dbt, 12 December 2026

`standardize.py`'s SQL moved into dbt models, and the 48 rules into dbt tests. To check the move changed nothing, the
archive was downloaded and loaded again, the old `standardize.py` (from the commit before the change) was run as a
baseline, then the dbt build, then every later step. Same machine and pinned environment as above, plus dbt-core 1.12,
dbt-duckdb and Dagster from `requirements.txt`.

## Runtime

| Step | Time | Notes |
|---|---|---|
| `download_ddl.py` | 28.9 min | Stopped once the five needed members were saved |
| `load.py` | 5.8 min | 80,935,944 case rows and 76,811,357 act rows; every table's Parquet row count equals its CSV row count |
| old `standardize.py`, as the baseline | 6.3 min | Its outputs set aside for the comparison below |
| `transform.py` (dbt build) | about 19 min | 92 nodes: 27 models and 65 tests (the 48 rules, the guards and the column tests). `fct_case` took 17.8 min of it, alongside the rule tests; 6.6 min when run alone. The laptop slept during this run, and the figure leaves the pause out |
| `analysis.py` | 2.6 min | |
| `model.py` | 2.3 min | |
| `quality.py` | 2.5 min | 48 rules |
| `export_maps`, `findings`, `scorecard`, `recalc_excel`, `brief`, `memo`, `write_readme` | 0.8 min | |
| **Total after download** | **about 35 min** | 21.1 min in November. The difference is the dbt build: it runs the 48 rules as tests on top of `quality.py`, and it writes `fct_case` more slowly inside a full build than alone (below) |

## What reproduced

- **The dbt marts equal the old step's output**, built from the same Parquet. The four `map_*` tables, `dim_district`
  and `dim_state` match row for row (`EXCEPT ALL` both ways, same schema). `fct_case` has the same row count in every
  filing year and the same order-independent checksum over every column.
- **The rule tests agree with the issue log.** For all 48 rules, the dbt test and the committed `dq_rules.csv` report
  the same failures and the same rows checked. The 36 rules with known failures warn; none is above its ceiling.
- **Every later output reproduces except the Cox sample.** Of the 49 files in `data/mart`, 23 are byte-identical, 16
  differ only in row order, 5 only in line endings, and `q5_districts` only in the sixteenth decimal place of two
  rates (summation order). The remaining four depend on the Cox model's sample, below.

## What did not, and why

| What changed | Cause | What was done |
|---|---|---|
| Cox hazard ratios moved by sampling noise: Odisha 0.424 to 0.421, Bihar 0.429 to 0.430, bail 8.47 to 8.70, concordance 0.7045 to 0.7046; the largest move in the hazard-ratio table was 6% | `model.py` draws its 3 lakh cases with DuckDB's seeded reservoir sample, which depends on the order of rows in `fact_case`. DuckDB's parallel joins do not keep row order (`preserve_insertion_order` is off), so the order depends on how the build ran | The committed outputs are kept: this change moves no result, and the project already reports that a second seed moves the ratios by about 1% |
| Example records in `issue_log.csv` | The same sampling | None needed: they are illustrations |

## Problems found on the way

- **The first full dbt build stopped at the Python models.** dbt-duckdb applies the profile's `settings` again on every
  new cursor, and once a query has spilled to disk DuckDB refuses to set `temp_directory` again. The fixture never
  spills, so CI could not have caught it. Memory and spill settings are now `config_options`, applied once when the
  database opens (`dbt/profiles.yml`).
- **`fct_case` took 22.5 minutes** in the full build with dbt-duckdb's `external` materialization. That materialization first inserts the
  whole result into a table in the DuckDB file, then writes it with `PARTITION_BY`, which sends a whole year through
  one file writer: 2018 took 114 seconds that way and 29 as a plain `COPY`. A union of per-year queries did not help
  (27 minutes). The `parquet_partitions` materialization (`dbt/macros/materializations/`) writes each year with its own
  `COPY`, as the old step did: 6.6 minutes alone.
- **A re-run could have counted cases twice.** `overwrite_or_ignore` keeps any file the new write does not replace: a
  test write of 30 rows over a 3M-row folder left 2,631,390 rows readable. The guard test would have failed the build,
  but the materialization now empties the folder first, so the files cannot go stale.
- **The filing year came back as BIGINT.** It is read from the folder name (`year=2018`), so DuckDB guessed its type;
  the source column is SMALLINT. The view and `pipeline/common.py` now pin it.
- **Per-year writes slow down in a long-lived connection.** At the end of a nine-year run, 2018 took 94 seconds; in a
  fresh process, 22 to 29. A lower memory limit did not change it, and the old step shows the same (its 2018 took 82
  seconds after the other years). This is why `fct_case` is slower inside a full build than alone. Not resolved.
- **Raw archives deleted after loading**, as in November, once every Parquet row count matched its CSV.
