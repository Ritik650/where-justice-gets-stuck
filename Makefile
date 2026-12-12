# The delay-risk model (src/ml), step by step. Each target runs one step on the profile in config.yaml:
#
#   make all                    the real data (downloads 5.1 GB on first run)
#   make all PROFILE=fixture    a synthetic fixture with the same schema, in about a minute (CI runs this)
#
# On Windows, run with GNU make (for example `mingw32-make`) from a shell where `python` is the project venv,
# or pass PYTHON=.venv/Scripts/python.exe.

PYTHON ?= python
PROFILE ?= full
export ML_PROFILE := $(PROFILE)
export MLFLOW_DISABLE_AGENT_HINT := 1
ML := $(PYTHON) -X utf8 -m src.ml

.PHONY: all data dq features train evaluate report test lint mlflow manifest site pipeline clean-ml         dbt dbt-fixture dbt-tests dbt-docs dagster dagster-fixture

all: data dq features train evaluate report

## data: source Parquet for the profile (full: download, load and standardise; fixture: generate)
data:
	$(ML).data

## dq: the label, its exclusions with row counts, class balance and label checks
dq:
	$(ML).dq

## features: stratified sample, point-in-time features, then the temporal and unseen-court splits
features:
	$(ML).sample
	$(ML).features
	$(ML).split

## train: baselines B0-B2, logistic regression, LightGBM grid, Cox model and the experiments, all logged
train:
	$(ML).train

## evaluate: test metrics, bootstrap intervals, slices, calibration, importance, error analysis
evaluate:
	$(ML).evaluate

## report: reports/ml_poc_report.md, figures, model card (and the README, on the full profile)
report:
	$(ML).report

test:
	$(PYTHON) -m pytest tests -q

lint:
	$(PYTHON) -m ruff check src tests pipeline dashboard dbt orchestration

## dbt: build the analysis tables with dbt on data/parquet and run the 48 rule tests and the guards
dbt:
	$(PYTHON) -I pipeline/transform.py build

## dbt-fixture: the same on the synthetic fixture (generated first), into data/fixture/dbt
dbt-fixture:
	$(PYTHON) -X utf8 -m src.ml.fixture
	$(PYTHON) -I pipeline/transform.py build --fixture

## dbt-tests: regenerate dbt/tests/dq from sql/dq_rules.sql (CI checks they match)
dbt-tests:
	$(PYTHON) dbt/generate_dq_tests.py

## dbt-docs: lineage docs as one static page, copied to site/dbt-docs/ for GitHub Pages (make site, then publish_site.py)
dbt-docs:
	$(PYTHON) -I pipeline/transform.py docs

## dagster: the Dagster UI on the full data (http://127.0.0.1:3000)
dagster:
	$(PYTHON) -m dagster dev -m orchestration.wjgs_orchestration.definitions

## dagster-fixture: the fixture_build job, as CI runs it: fixture -> dbt build (models, tests) -> issue log
dagster-fixture:
	$(PYTHON) -I pipeline/transform.py parse --fixture
	WJGS_PROFILE=fixture $(PYTHON) -m dagster job execute -m orchestration.wjgs_orchestration.definitions -j fixture_build

## mlflow: load every logged run (reports/experiments.csv) into the local MLflow store; then `mlflow ui --backend-store-uri sqlite:///mlflow.db`
mlflow:
	$(ML).tracking --sync

## manifest: refresh data/MANIFEST.md from the raw files on disk
manifest:
	$(ML).manifest

## site: the always-on static copy of the dashboard in site/ (publish with pipeline/publish_site.py --push)
site:
	$(PYTHON) -I -X utf8 pipeline/build_site.py

## pipeline: the descriptive project (marts, dashboard tables, brief, scorecard) from pipeline/run_all.py
pipeline:
	$(PYTHON) -I pipeline/run_all.py

clean-ml:
	$(ML).clean
