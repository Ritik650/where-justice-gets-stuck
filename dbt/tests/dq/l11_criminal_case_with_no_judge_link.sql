{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>740000',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L11', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.74}
) }}
-- L11: Criminal case with no judge link
-- Linkage, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Excluded from Q4 only. DDL states that links exist only for criminal cases and match 50-75% of them.
-- Warns on any failure; errors above a failure rate of 0.74 (740,000 per million rows checked).
with rule_result as (
    SELECT state_code, year, count(*) FILTER (NOT has_judge_row) AS failures, count(*) AS checked
    FROM {{ ref('fct_case') }} WHERE criminal = 1 GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, sum(checked) as checked
    from rule_result
)

select
    'L11' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
