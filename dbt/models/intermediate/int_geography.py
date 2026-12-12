"""Each DDL district linked to a Census 2011 population unit, with the manual crosswalk fixes applied.

Returns dim_district; int_state_population sums the units each state reaches. The rules are in
pipeline/standardize.py (geography_frames).
"""
import os
import sys
from pathlib import Path


def pipeline_dir() -> Path:
    start = Path(os.environ.get("WJGS_ROOT", Path.cwd())).resolve()
    for folder in (start, *start.parents):
        if (folder / "pipeline" / "mappings.py").exists():
            return folder / "pipeline"
    raise FileNotFoundError("pipeline/mappings.py not found; set WJGS_ROOT to the repository root")


def model(dbt, session):
    dbt.config(materialized="table")
    sys.path.insert(0, str(pipeline_dir()))
    from standardize import geography_frames

    district, _ = geography_frames(
        dbt.ref("stg_reference__census_districts").df(),
        dbt.ref("stg_ddl__district_key").df(),
        dbt.ref("stg_ddl__state_key").df(),
        dbt.ref("stg_reference__crosswalk_overrides").df(),
    )
    return district
