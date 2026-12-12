{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>59000',
    tags=['dq_rule', 'completeness', 'low'],
    meta={'rule_id': 'C03', 'dimension': 'Completeness', 'severity': 'Low', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.059}
) }}
-- C03: First hearing date missing
-- Completeness, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. First-hearing date is not used in duration metrics.
-- Warns on any failure; errors above a failure rate of 0.059 (59,000 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (date_first_list IS NULL) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'C03' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
