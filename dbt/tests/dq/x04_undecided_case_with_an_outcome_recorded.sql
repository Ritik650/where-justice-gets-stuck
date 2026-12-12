{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>17000',
    tags=['dq_rule', 'consistency', 'high'],
    meta={'rule_id': 'X04', 'dimension': 'Consistency', 'severity': 'High', 'status': 'Open', 'grain': 'case', 'max_rate': 0.017}
) }}
-- X04: Undecided case with an outcome recorded
-- Consistency, severity High, status Open. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept as open (censored). Counted separately so pendency can be read with and without them.
-- Warns on any failure; errors above a failure rate of 0.017 (17,000 per million rows checked).
with scored as (
    select
        count(*) filter (where NOT decided) as checked,
        count(*) filter (where (NOT decided AND disp_group <> 'Missing') and (NOT decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X04' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
