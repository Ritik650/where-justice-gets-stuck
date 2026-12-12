{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>750',
    tags=['dq_rule', 'validity', 'low'],
    meta={'rule_id': 'V06', 'dimension': 'Validity', 'severity': 'Low', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.00075}
) }}
-- V06: Next hearing more than five years after data collection ended
-- Validity, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Next-hearing date is not used in any metric.
-- Warns on any failure; errors above a failure rate of 0.00075 (750 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (date_next_list > collection_end_plus_5y) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V06' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
