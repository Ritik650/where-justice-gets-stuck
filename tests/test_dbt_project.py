"""The dbt project (dbt/) against the rest of the code: one source for each rule, date and label.

The parity test needs a fixture build (`make dbt-fixture`, or the Dagster fixture_build job, as CI runs it) and skips
without one.
"""
import re
import subprocess
import sys
from pathlib import Path

import pandas as pd
import pytest
import yaml

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "pipeline"))
import mappings as M  # noqa: E402
from quality import parse_rules  # noqa: E402
from standardize import ANALYSIS_CUTOFF, COLLECTION_END, geography_frames, mapping_frame  # noqa: E402

DBT = ROOT / "dbt"
FIXTURE = ROOT / "data" / "fixture"


def test_generated_rule_tests_match_the_catalogue():
    out = subprocess.run([sys.executable, str(DBT / "generate_dq_tests.py"), "--check"], capture_output=True, text=True)
    assert out.returncode == 0, out.stdout + out.stderr


def test_every_rule_has_one_test_and_a_ceiling():
    rules = parse_rules(ROOT / "sql" / "dq_rules.sql")
    assert len(rules) == 48
    tests = sorted(p.name.split("_")[0].upper() for p in (DBT / "tests" / "dq").glob("*.sql"))
    assert tests == sorted(r.id for r in rules)
    text = (ROOT / "sql" / "dq_rules.sql").read_text(encoding="utf8")
    rates = [float(x) for x in re.findall(r"(?m)^-- max_rate: (.*)$", text)]
    assert len(rates) == 48 and all(0 <= r < 1 for r in rates)


def test_dates_agree_with_the_python_steps():
    project = yaml.safe_load((DBT / "dbt_project.yml").read_text(encoding="utf8"))
    assert project["vars"]["analysis_cutoff"] == ANALYSIS_CUTOFF
    assert project["vars"]["collection_end"] == COLLECTION_END


def test_fct_case_defaults_match_the_mapping_constants():
    sql = (DBT / "models" / "marts" / "core" / "fct_case.sql").read_text(encoding="utf8")
    for label in (M.TYPE_OTHER, M.STAGE_NONE, M.ACT_BLANK):
        assert f"'{label}'" in sql


def test_accepted_values_cover_every_category_the_rules_can_produce():
    spec = yaml.safe_load((DBT / "models" / "marts" / "_marts__models.yml").read_text(encoding="utf8"))
    fct = next(m for m in spec["models"] if m["name"] == "fct_case")
    accepted = {c["name"]: set(c["data_tests"][0]["accepted_values"]["arguments"]["values"])
                for c in fct["columns"] if c.get("data_tests") and isinstance(c["data_tests"][0], dict)}
    accepted["disp_group"] = {v.replace("''", "'") for v in accepted["disp_group"]}
    assert accepted["type_category"] == {n for n, _ in M.TYPE_RULES} | {M.TYPE_OTHER}
    assert accepted["stage"] == set(M.STAGE_ORDER)
    assert accepted["disp_group"] == set(M.DISPOSITION_GROUPS.values()) | {"Missing", "Generic 'disposed'"}
    assert accepted["act_family"] == {f for _, f, _ in M.ACT_RULES} | {"Unknown", "Other"}


def test_mapping_frame_keeps_the_columns_downstream_reads():
    key = pd.DataFrame({"year": ["2015", "2015", "x"], "type_name": ["1", "2", "3"],
                        "type_name_s": ["bail appl.", "o.s.", "?"], "count": ["5", "6", "7"]})
    out = mapping_frame("type", key)
    assert list(out.columns) == ["year", "type_name", "type_name_s", "count", "type_category"]
    assert out["type_category"].tolist() == ["Bail", "Civil suit"]  # the row with no usable year is dropped
    act = mapping_frame("act", pd.DataFrame({"act": ["1", "bad"], "act_s": ["The Indian Penal Code", "x"], "count": ["9", "1"]}))
    assert list(act.columns) == ["act", "act_s", "act_canonical", "act_family", "declared_count"]
    assert act.loc[0, "act_canonical"] == "Indian Penal Code" and len(act) == 1


def test_geography_applies_overrides_and_sums_state_population():
    census = pd.DataFrame({"District code": ["1", "2"], "State name": ["S", "S"], "District name": ["A", "B"],
                           "Population": ["100", "50"]})
    districts = pd.DataFrame({"year": ["2018"] * 3, "state_code": ["01"] * 3, "state_name": ["Orissa"] * 3,
                              "dist_code": ["01", "02", "03"], "district_name": ["A", "B", "Tribunal"],
                              "pc11_district_id": ["1", "", "2"]})
    states = pd.DataFrame({"state_code": ["01"], "state_name": ["Orissa"]})
    overrides = pd.DataFrame({"state_code": ["01", "01"], "dist_code": ["02", "03"], "ddl_name": ["B", "Tribunal"],
                              "census_state": ["S", None], "census_district": ["B", None], "link_type": ["renamed", "non_territorial"]})
    dim, st = geography_frames(census, districts, states, overrides)
    assert dim.set_index("dist_code")["link_type"].to_dict() == {"01": "ddl_crosswalk", "02": "renamed", "03": "non_territorial"}
    assert pd.isna(dim.set_index("dist_code").loc["03", "pc11_id"])
    assert st.loc[0, "state_name"] == "Odisha" and st.loc[0, "population"] == 150


fixture_build = pytest.mark.skipif(not (FIXTURE / "wjgs_dbt.duckdb").exists() or not (FIXTURE / "mart" / "dq_rules.csv").exists(),
                                   reason="no fixture dbt build; run make dbt-fixture")


@fixture_build
def test_dbt_tests_and_the_issue_log_agree_on_every_rule():
    import duckdb

    con = duckdb.connect(str(FIXTURE / "wjgs_dbt.duckdb"), read_only=True)
    tables = [t for (t,) in con.execute("SELECT table_name FROM information_schema.tables WHERE table_schema = 'dq'").fetchall()]
    dbt = pd.concat([con.execute(f'SELECT rule_id, failures, checked FROM dq."{t}"').df() for t in tables]).set_index("rule_id")
    con.close()
    log = pd.read_csv(FIXTURE / "mart" / "dq_rules.csv").set_index("rule_id")[["failures", "checked"]]
    assert len(dbt) == 48
    joined = log.join(dbt, lsuffix="_log", rsuffix="_dbt")
    assert (joined["failures_log"] == joined["failures_dbt"]).all(), joined[joined["failures_log"] != joined["failures_dbt"]]
    assert (joined["checked_log"] == joined["checked_dbt"]).all(), joined[joined["checked_log"] != joined["checked_dbt"]]


@fixture_build
def test_fct_case_is_one_file_per_year_and_keeps_the_year_type():
    import duckdb

    folders = sorted((FIXTURE / "dbt" / "fact_case").glob("year=*"))
    assert folders, "no fact_case partitions"
    assert all(sorted(p.name for p in d.iterdir()) == ["data_0.parquet"] for d in folders)
    con = duckdb.connect(str(FIXTURE / "wjgs_dbt.duckdb"), read_only=True)
    columns = con.execute("DESCRIBE marts.fct_case").fetchall()
    con.close()
    assert columns[0][:2] == ("year", "SMALLINT")
