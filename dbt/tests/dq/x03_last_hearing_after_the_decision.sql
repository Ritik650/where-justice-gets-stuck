{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>16000',
    tags=['dq_rule', 'consistency', 'medium'],
    meta={'rule_id': 'X03', 'dimension': 'Consistency', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.016}
) }}
-- X03: Last hearing after the decision
-- Consistency, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. Decision date is used as the end of the case.
-- Warns on any failure; errors above a failure rate of 0.016 (16,000 per million rows checked).
with scored as (
    select
        count(*) filter (where decided) as checked,
        count(*) filter (where (decided AND date_last_list > date_of_decision AND date_last_list <> DATE '5000-01-01') and (decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X03' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
