{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>31000',
    tags=['dq_rule', 'validity', 'medium'],
    meta={'rule_id': 'V09', 'dimension': 'Validity', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.031}
) }}
-- V09: Last-hearing date is the placeholder 5000-01-01
-- Validity, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Read as missing. It is not used in any duration, and the stale-case check compares earlier dates only.
-- Warns on any failure; errors above a failure rate of 0.031 (31,000 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (date_last_list = DATE '5000-01-01') and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V09' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
