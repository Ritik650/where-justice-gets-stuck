{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>3700',
    tags=['dq_rule', 'consistency', 'medium'],
    meta={'rule_id': 'X06', 'dimension': 'Consistency', 'severity': 'Medium', 'status': 'Open', 'grain': 'case', 'max_rate': 0.0037}
) }}
-- X06: Never-decided case with no hearing in the two years before the cut-off
-- Consistency, severity Medium, status Open. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept as open. Could be real inactivity or an unclosed record, so it is reported as a stale share.
-- Warns on any failure; errors above a failure rate of 0.0037 (3,700 per million rows checked).
with scored as (
    select
        count(*) filter (where NOT decided) as checked,
        count(*) filter (where (NOT decided AND date_last_list < cutoff_minus_2y) and (NOT decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X06' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
