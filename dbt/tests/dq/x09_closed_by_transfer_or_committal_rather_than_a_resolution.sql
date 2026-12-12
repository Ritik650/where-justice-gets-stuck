{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>110000',
    tags=['dq_rule', 'consistency', 'medium'],
    meta={'rule_id': 'X09', 'dimension': 'Consistency', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.11}
) }}
-- X09: Closed by transfer or committal rather than a resolution
-- Consistency, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Counted as closed in the main curves, to match official disposal counts. Removed in the sensitivity curve.
-- Warns on any failure; errors above a failure rate of 0.11 (110,000 per million rows checked).
with scored as (
    select
        count(*) filter (where decided) as checked,
        count(*) filter (where (decided AND disp_group = 'Transferred / committed') and (decided)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X09' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
