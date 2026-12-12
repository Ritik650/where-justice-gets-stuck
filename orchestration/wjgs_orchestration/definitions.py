"""Dagster definitions: the whole project as one asset graph, from the DDL archive to the dashboard tables.

    dagster dev -m orchestration.wjgs_orchestration.definitions          the UI, on the full data
    WJGS_PROFILE=fixture dagster dev -m orchestration.wjgs_orchestration.definitions
    dagster job execute -m orchestration.wjgs_orchestration.definitions -j fixture_build   (what CI runs)

The graph:

    ddl_archive -> ddl/* (typed Parquet) -> dbt: staging -> intermediate -> marts (fct_case, dims, maps)
                                                    |  48 data-quality rules and the guards run as dbt tests,
                                                    |  which Dagster shows as asset checks on each model
                                                    v
                         dq_report, analysis_marts -> cox_model -> findings -> scorecard, brief, findings_memo, readme

Each Python asset runs one existing pipeline script in a subprocess, so `python pipeline/run_all.py` and Dagster
build the same files. The DDL archive is a fixed 2010-2018 extract, so there is no schedule: a run is started by hand
when code or rules change. With WJGS_PROFILE=fixture every path points at the synthetic fixture (src/ml/fixture.py),
and only the steps that make sense on simulated data are in the job.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path

import dagster as dg
from dagster_dbt import DagsterDbtTranslator, DbtCliResource, DbtProject, dbt_assets

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "pipeline"))
from transform import dbt_env, prepare_folders  # noqa: E402

PROFILE = os.environ.get("WJGS_PROFILE", "full")
FIXTURE = PROFILE == "fixture"
ENV = dbt_env(fixture=FIXTURE)
os.environ.update(ENV)  # dbt reads its paths and target from these; the pipeline scripts inherit them too
prepare_folders(ENV)

DDL_TABLES = ["cases", "acts_sections", "judge_case_merge_key", "judges_clean", "act_key", "type_name_key",
              "purpose_name_key", "disp_name_key", "cases_state_key", "cases_district_key", "cases_court_key"]

# The dbt next to this Python, so a virtual environment works without being activated.
DBT_EXE = shutil.which("dbt", path=str(Path(sys.executable).parent)) or "dbt"
dbt_project = DbtProject(project_dir=ROOT / "dbt", profiles_dir=ROOT / "dbt", target=ENV["WJGS_TARGET"])
dbt_project.prepare_if_dev()


def run_script(context: dg.AssetExecutionContext, *args: str) -> None:
    """Run one pipeline script with the profile's paths, streaming its output into the Dagster log."""
    # -I keeps the working directory off sys.path for scripts; a module (-m src.ml...) needs it, so it runs without.
    cmd = [sys.executable, *([] if args[0] == "-m" else ["-I"]), "-u", "-X", "utf8", *args]
    context.log.info("running " + " ".join(args))
    proc = subprocess.Popen(cmd, cwd=ROOT, env={**os.environ, **ENV}, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, encoding="utf8", errors="replace")
    for line in proc.stdout:
        context.log.info(line.rstrip())
    if proc.wait():
        raise dg.Failure(f"{' '.join(args)} exited with code {proc.returncode}")


def files_metadata(*paths: Path) -> dict:
    existing = [p for p in paths if p.exists()]
    return {"files": dg.MetadataValue.json([str(p.relative_to(ROOT)) for p in existing]),
            "bytes": sum(p.stat().st_size for p in existing)}


# ---------------------------------------------------------------- ingest

@dg.asset(group_name="ingest", description="The DDL eCourts archive: CSV members of the 5.1 GB Dropbox stream, CRC-checked.")
def ddl_archive(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    raw = ROOT / "data" / "raw" / "ddl"
    if FIXTURE:
        run_script(context, "-m", "src.ml.fixture", "--out", ENV["WJGS_RAW"])
        return dg.MaterializeResult(metadata={"source": "synthetic fixture (src/ml/fixture.py)"})
    if (raw / "manifest.json").exists() or (ROOT / "data" / "parquet" / "cases").exists():
        context.log.info("archive already downloaded, or Parquet already built from it")
    else:
        run_script(context, "pipeline/download_ddl.py")
    return dg.MaterializeResult(metadata=files_metadata(*sorted(raw.rglob("*.tar.gz"))))


@dg.multi_asset(
    group_name="ingest",
    specs=[dg.AssetSpec(dg.AssetKey(["ddl", t]), deps=[ddl_archive], description=f"Typed Parquet for DDL's {t} table.")
           for t in DDL_TABLES],
)
def ddl_parquet(context: dg.AssetExecutionContext):
    """pipeline/load.py: stream each CSV out of its archive into typed Parquet, one file per filing year for cases."""
    if not FIXTURE:
        run_script(context, "pipeline/load.py")
    for t in DDL_TABLES:
        yield dg.MaterializeResult(asset_key=dg.AssetKey(["ddl", t]))


census_csv = dg.AssetSpec(dg.AssetKey(["reference", "census2011_districts_raw"]), group_name="ingest",
                          description="Census 2011 district populations, kept in git (data/external).")
crosswalk_csv = dg.AssetSpec(dg.AssetKey(["reference", "district_crosswalk_overrides"]), group_name="ingest",
                             description="Hand-checked fixes to DDL's district crosswalk, kept in git.")


# ---------------------------------------------------------------- transform (dbt)

class Translator(DagsterDbtTranslator):
    def get_group_name(self, dbt_resource_props) -> str | None:
        return "transform"


@dbt_assets(manifest=dbt_project.manifest_path, project=dbt_project, dagster_dbt_translator=Translator())
def dbt_models(context: dg.AssetExecutionContext, dbt: DbtCliResource):
    """dbt build: models, the 48 data-quality rule tests and the guard tests, in dependency order."""
    yield from dbt.cli(["build"], context=context).stream()


# ---------------------------------------------------------------- analysis and outputs

MART = Path(ENV["WJGS_MART"])
OUTPUTS = Path(ENV["WJGS_OUTPUTS"])


@dg.asset(group_name="analysis", deps=[dg.AssetKey(["marts", "fct_case"]), dg.AssetKey(["intermediate", "int_dq_case"]), dg.AssetKey(["marts", "dim_district"])])
def dq_report(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/quality.py: every rule by state and year, with sample records, and the issue log."""
    run_script(context, "pipeline/quality.py")
    return dg.MaterializeResult(metadata=files_metadata(MART / "dq_rules.csv", MART / "dq_results.parquet", MART / "issue_log.csv"))


@dg.asset(group_name="analysis", deps=[dg.AssetKey(["marts", "fct_case"]), dg.AssetKey(["marts", "dim_district"]), dg.AssetKey(["marts", "dim_state"])])
def analysis_marts(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/analysis.py: Kaplan-Meier survival curves and the other questions, as small aggregate tables."""
    run_script(context, "pipeline/analysis.py")
    return dg.MaterializeResult(metadata=files_metadata(*sorted(MART.glob("q*.parquet"))))


@dg.asset(group_name="analysis", deps=[analysis_marts])
def cox_model(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/model.py: Cox proportional-hazards model of what drives time to closure."""
    run_script(context, "pipeline/model.py")
    return dg.MaterializeResult(metadata=files_metadata(MART / "model_hazard_ratios.parquet", MART / "model_summary.json"))


@dg.asset(group_name="analysis", deps=[dg.AssetKey(["marts", "map_act"]), dg.AssetKey(["marts", "map_type"]), dg.AssetKey(["marts", "map_purpose"])])
def mapping_exports(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/export_maps.py: the mapping tables as CSV, for review in git."""
    run_script(context, "pipeline/export_maps.py")
    return dg.MaterializeResult(metadata=files_metadata(*sorted(MART.glob("map_*.csv"))))


@dg.asset(group_name="outputs", deps=[dq_report, analysis_marts, cox_model, mapping_exports])
def findings(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/findings.py: every number and sentence the dashboard, brief, scorecard and README use."""
    run_script(context, "pipeline/findings.py")
    return dg.MaterializeResult(metadata=files_metadata(MART / "findings.json"))


@dg.asset(group_name="outputs", deps=[findings])
def scorecard(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/scorecard.py and recalc_excel.py: the Excel data-quality scorecard with live formulas."""
    run_script(context, "pipeline/scorecard.py")
    run_script(context, "pipeline/recalc_excel.py")
    return dg.MaterializeResult(metadata=files_metadata(OUTPUTS / "data_quality_scorecard.xlsx"))


@dg.asset(group_name="outputs", deps=[findings])
def brief(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/brief.py: chart images and the two-page PDF brief."""
    run_script(context, "pipeline/brief.py")
    return dg.MaterializeResult(metadata=files_metadata(OUTPUTS / "where_justice_gets_stuck_brief.pdf"))


@dg.asset(group_name="outputs", deps=[findings])
def findings_memo(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/memo.py: the one-page findings memo, Markdown and PDF."""
    run_script(context, "pipeline/memo.py")
    return dg.MaterializeResult(metadata=files_metadata(ROOT / "docs" / "findings_memo.md", OUTPUTS / "findings_memo.pdf"))


@dg.asset(group_name="outputs", deps=[findings, scorecard, brief, findings_memo])
def readme(context: dg.AssetExecutionContext) -> dg.MaterializeResult:
    """pipeline/write_readme.py: the README, generated from findings.json."""
    run_script(context, "pipeline/write_readme.py")
    return dg.MaterializeResult(metadata=files_metadata(ROOT / "README.md"))


transform_assets = dg.AssetSelection.assets(dbt_models)
full_build = dg.define_asset_job("full_build", selection=dg.AssetSelection.all(),
                                 description="Everything, from the archive download to the README.")
transform_and_check = dg.define_asset_job(
    "transform_and_check", selection=transform_assets | dg.AssetSelection.assets(dq_report),
    description="dbt build (models, 48 rule tests, guards) and the issue log, from Parquet already on disk.")
# On the fixture: generate it, run dbt and the issue log. The analysis steps need real states and districts.
fixture_build = dg.define_asset_job(
    "fixture_build",
    selection=dg.AssetSelection.assets(ddl_archive, ddl_parquet) | transform_assets | dg.AssetSelection.assets(dq_report),
    description="The synthetic fixture through dbt and the issue log, as CI runs it.")

defs = dg.Definitions(
    assets=[ddl_archive, ddl_parquet, census_csv, crosswalk_csv, dbt_models, dq_report, analysis_marts, cox_model,
            mapping_exports, findings, scorecard, brief, findings_memo, readme],
    jobs=[full_build, transform_and_check, fixture_build],
    resources={"dbt": DbtCliResource(project_dir=dbt_project, dbt_executable=DBT_EXE)},
)
