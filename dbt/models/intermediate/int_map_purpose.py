"""Each raw hearing-purpose label to a stage of the trial, using the rules in pipeline/mappings.py."""
import os
import sys
from pathlib import Path


def pipeline_dir() -> Path:
    """pipeline/ in the repository, found from WJGS_ROOT or by walking up from where dbt runs."""
    start = Path(os.environ.get("WJGS_ROOT", Path.cwd())).resolve()
    for folder in (start, *start.parents):
        if (folder / "pipeline" / "mappings.py").exists():
            return folder / "pipeline"
    raise FileNotFoundError("pipeline/mappings.py not found; set WJGS_ROOT to the repository root")


def model(dbt, session):
    dbt.config(materialized="table")
    sys.path.insert(0, str(pipeline_dir()))
    from standardize import mapping_frame

    return mapping_frame("purpose", dbt.ref("stg_ddl__purpose_name_key").df())
