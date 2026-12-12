{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>4100',
    tags=['dq_rule', 'completeness', 'high'],
    meta={'rule_id': 'C02', 'dimension': 'Completeness', 'severity': 'High', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.0041}
) }}
-- C02: Decided case with no recorded outcome
-- Completeness, severity High, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept in duration metrics. Reported as outcome unknown.
-- Warns on any failure; errors above a failure rate of 0.0041 (4,100 per million rows checked).
with scored as (
    select
        count(*) filter (where decided) as checked,
        count(*) filter (where (decided AND disp_group = 'Missing') and (decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'C02' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
