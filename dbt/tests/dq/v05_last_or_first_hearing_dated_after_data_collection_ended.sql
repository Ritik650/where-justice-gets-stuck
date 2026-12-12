{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>590',
    tags=['dq_rule', 'validity', 'medium'],
    meta={'rule_id': 'V05', 'dimension': 'Validity', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.00059}
) }}
-- V05: Last or first hearing dated after data collection ended
-- Validity, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: The hearing date is ignored when computing time since last hearing.
-- Warns on any failure; errors above a failure rate of 0.00059 (590 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where ((date_last_list > collection_end AND date_last_list <> DATE '5000-01-01') OR date_first_list > collection_end) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V05' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
