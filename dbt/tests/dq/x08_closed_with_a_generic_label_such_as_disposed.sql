{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>310000',
    tags=['dq_rule', 'consistency', 'low'],
    meta={'rule_id': 'X08', 'dimension': 'Consistency', 'severity': 'Low', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.31}
) }}
-- X08: Closed with a generic label such as 'disposed'
-- Consistency, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept in duration metrics. Excluded from any outcome reading.
-- Warns on any failure; errors above a failure rate of 0.31 (310,000 per million rows checked).
with scored as (
    select
        count(*) filter (where decided) as checked,
        count(*) filter (where (decided AND disp_group = 'Generic ''disposed''') and (decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X08' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
