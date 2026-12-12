"""Write one dbt test per rule in sql/dq_rules.sql, into dbt/tests/dq/.

The rule catalogue stays the single source of truth: pipeline/quality.py reads it for the state-by-year breakdown and
the issue log, and this script turns each rule into a dbt test that gates the build. CI runs it with --check, which
fails if a generated file is out of date.

Each test returns one row: the rule's failures, the rows it checked, and the failure rate in parts per million.
dbt then decides:
    pass   no failures
    warn   failures at or below the rule's ceiling (`max_rate` in the catalogue): a known, documented problem
    error  failures above the ceiling: the data or the code has changed, and the build stops
The rate is rounded up, so a single failing row in 81M still counts.

    python dbt/generate_dq_tests.py           write the tests
    python dbt/generate_dq_tests.py --check   exit 1 if any test differs from the catalogue
"""
from __future__ import annotations

import argparse
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "pipeline"))
from quality import parse_rules  # noqa: E402

CATALOGUE = ROOT / "sql" / "dq_rules.sql"
OUT = ROOT / "dbt" / "tests" / "dq"

# Names the rule bodies use (the views pipeline/quality.py registers) and the dbt models they stand for.
RELATIONS = {
    "v_dq_case": "ref('int_dq_case')",
    "cases": "ref('stg_ddl__cases')",
    "fact": "ref('fct_case')",
    "map_type": "ref('map_type')",
    "map_purpose": "ref('map_purpose')",
    "map_disp": "ref('map_disp')",
    "map_act": "ref('map_act')",
    "judge_key": "ref('stg_ddl__judge_case_merge')",
    "dim_district": "ref('dim_district')",
    "cases_state_key": "ref('stg_ddl__state_key')",
    "cases_court_key": "ref('stg_ddl__court_key')",
    "acts": "ref('stg_ddl__acts_sections')",
    "judges": "ref('stg_ddl__judges')",
}
# A relation name directly after FROM or JOIN (optionally ANTI/LEFT/...), so column names such as `year` are untouched.
REL_RE = re.compile(r"(?i)\b(FROM|JOIN)(\s+)(" + "|".join(sorted(RELATIONS, key=len, reverse=True)) + r")\b")


def slug(text: str, limit: int = 60) -> str:
    words = re.sub(r"[^a-z0-9]+", " ", text.lower()).split()
    out = ""
    for w in words:
        if len(out) + len(w) + 1 > limit:
            break
        out = f"{out}_{w}" if out else w
    return out


def to_dbt(sql: str) -> str:
    # One set rule reads a single year's case file per pass ({cases_year}). dbt runs it once over all years.
    sql = re.sub(r"read_parquet\('\{cases_year\}'\)", "cases", sql)
    return REL_RE.sub(lambda m: f"{m.group(1)}{m.group(2)}{{{{ {RELATIONS[m.group(3)]} }}}}", sql)


def ceiling_ppm(rate: float) -> int:
    return int(math.floor(rate * 1_000_000))


def render(rule, max_rate: float) -> str:
    meta = (f"'rule_id': '{rule.id}', 'dimension': '{rule.dimension}', 'severity': '{rule.severity}', "
            f"'status': '{rule.status}', 'grain': '{rule.grain}'")
    head = f"""{{{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>{ceiling_ppm(max_rate)}',
    tags=['dq_rule', '{rule.dimension.lower()}', '{rule.severity.lower()}'],
    meta={{{meta}, 'max_rate': {max_rate}}}
) }}}}
-- {rule.id}: {rule.title}
-- {rule.dimension}, severity {rule.severity}, status {rule.status}. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: {rule.treatment}
-- Warns on any failure; errors above a failure rate of {max_rate:g} ({ceiling_ppm(max_rate):,} per million rows checked).
"""
    if rule.grain == "case":
        body = f"""with scored as (
    select
        count(*) filter (where {rule.applies_to}) as checked,
        count(*) filter (where ({rule.body}) and ({rule.applies_to})) as failures
    from {{{{ ref('int_dq_case') }}}}
)
"""
    else:
        inner = to_dbt(rule.body.replace("{year}", "year"))
        has_checked = re.search(r"(?i)\bAS checked\b", rule.body) is not None
        denominator = "sum(checked)" if has_checked else "(select count(*) from {{ ref('stg_ddl__cases') }})"
        indented = "\n".join("    " + line if line.strip() else line for line in inner.splitlines())
        body = f"""with rule_result as (
{indented}
),

scored as (
    select coalesce(sum(failures), 0) as failures, {denominator} as checked
    from rule_result
)
"""
    return head + body + f"""
select
    '{rule.id}' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
"""


def max_rates(text: str) -> dict[str, float]:
    out = {}
    for block in re.split(r"(?m)^(?=-- id: )", text)[1:]:
        meta = dict(re.findall(r"(?m)^-- (\w+): (.*)$", block))
        if "max_rate" not in meta:
            raise SystemExit(f"rule {meta['id']} has no max_rate line in {CATALOGUE.name}")
        out[meta["id"]] = float(meta["max_rate"])
    return out


def build() -> dict[Path, str]:
    rules = parse_rules(CATALOGUE)
    rates = max_rates(CATALOGUE.read_text(encoding="utf8"))
    return {OUT / f"{r.id.lower()}_{slug(r.title)}.sql": render(r, rates[r.id]) for r in rules}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()
    files = build()
    existing = set(OUT.glob("*.sql"))
    if a.check:
        stale = [p.name for p, text in files.items() if not p.exists() or p.read_text(encoding="utf8") != text]
        extra = [p.name for p in existing - set(files)]
        if stale or extra:
            sys.exit(f"dbt/tests/dq is out of date (stale: {stale}, extra: {extra}); run python dbt/generate_dq_tests.py")
        print(f"{len(files)} dq tests match sql/dq_rules.sql")
        return
    OUT.mkdir(parents=True, exist_ok=True)
    for p in existing - set(files):
        p.unlink()
    for p, text in files.items():
        p.write_text(text, encoding="utf8", newline="\n")
    print(f"wrote {len(files)} dq tests to {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
