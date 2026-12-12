{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>56000',
    tags=['dq_rule', 'consistency', 'low'],
    meta={'rule_id': 'X05', 'dimension': 'Consistency', 'severity': 'Low', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.056}
) }}
-- X05: Decided case with a later hearing scheduled
-- Consistency, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. Next-hearing date is not used in any metric.
-- Warns on any failure; errors above a failure rate of 0.056 (56,000 per million rows checked).
with scored as (
    select
        count(*) filter (where decided) as checked,
        count(*) filter (where (decided AND date_next_list > date_of_decision) and (decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X05' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
