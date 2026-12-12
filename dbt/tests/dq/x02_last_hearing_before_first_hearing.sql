{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>210000',
    tags=['dq_rule', 'consistency', 'medium'],
    meta={'rule_id': 'X02', 'dimension': 'Consistency', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.21}
) }}
-- X02: Last hearing before first hearing
-- Consistency, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. Time since last hearing uses the last-hearing date alone.
-- Warns on any failure; errors above a failure rate of 0.21 (210,000 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (date_last_list < date_first_list) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X02' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
