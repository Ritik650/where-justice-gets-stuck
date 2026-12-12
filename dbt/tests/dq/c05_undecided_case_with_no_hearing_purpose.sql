{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>23000',
    tags=['dq_rule', 'completeness', 'medium'],
    meta={'rule_id': 'C05', 'dimension': 'Completeness', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.023}
) }}
-- C05: Undecided case with no hearing purpose
-- Completeness, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Reported in the 'Not a stage / blank' bar of Q1.
-- Warns on any failure; errors above a failure rate of 0.023 (23,000 per million rows checked).
with scored as (
    select
        count(*) filter (where NOT decided) as checked,
        count(*) filter (where (NOT decided AND purpose_name IS NULL) and (NOT decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'C05' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
