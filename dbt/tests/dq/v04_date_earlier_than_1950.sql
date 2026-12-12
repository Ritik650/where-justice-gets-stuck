{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>560',
    tags=['dq_rule', 'validity', 'medium'],
    meta={'rule_id': 'V04', 'dimension': 'Validity', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.00056}
) }}
-- V04: Date earlier than 1950
-- Validity, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: The bad date is ignored. Rows with a bad decision date also fail V01.
-- Warns on any failure; errors above a failure rate of 0.00056 (560 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (least(date_of_filing, date_of_decision, date_first_list, date_last_list, date_next_list) < DATE '1950-01-01') and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V04' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
