{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'completeness', 'low'],
    meta={'rule_id': 'C06', 'dimension': 'Completeness', 'severity': 'Low', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.0}
) }}
-- C06: Judge designation missing
-- Completeness, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. Designation is descriptive only in this project.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (judge_position IS NULL) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'C06' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
