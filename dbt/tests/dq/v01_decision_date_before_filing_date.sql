{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>8800',
    tags=['dq_rule', 'validity', 'high'],
    meta={'rule_id': 'V01', 'dimension': 'Validity', 'severity': 'High', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.0088}
) }}
-- V01: Decision date before filing date
-- Validity, severity High, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Excluded from duration metrics. A negative duration has no meaning.
-- Warns on any failure; errors above a failure rate of 0.0088 (8,800 per million rows checked).
with scored as (
    select
        count(*) filter (where decided) as checked,
        count(*) filter (where (date_of_decision < date_of_filing) and (decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V01' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
