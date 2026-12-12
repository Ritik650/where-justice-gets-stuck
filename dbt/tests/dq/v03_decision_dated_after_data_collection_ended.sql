{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>2100',
    tags=['dq_rule', 'validity', 'high'],
    meta={'rule_id': 'V03', 'dimension': 'Validity', 'severity': 'High', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.0021}
) }}
-- V03: Decision dated after data collection ended
-- Validity, severity High, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Excluded from duration metrics. The date cannot be real, and the true date is unknown.
-- Warns on any failure; errors above a failure rate of 0.0021 (2,100 per million rows checked).
with scored as (
    select
        count(*) filter (where decided) as checked,
        count(*) filter (where (date_of_decision > collection_end) and (decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V03' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
