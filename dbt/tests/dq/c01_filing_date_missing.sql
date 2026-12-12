{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>4200',
    tags=['dq_rule', 'completeness', 'high'],
    meta={'rule_id': 'C01', 'dimension': 'Completeness', 'severity': 'High', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.0042}
) }}
-- C01: Filing date missing
-- Completeness, severity High, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Excluded from every duration metric because the clock has no start.
-- Warns on any failure; errors above a failure rate of 0.0042 (4,200 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (date_of_filing IS NULL) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'C01' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
