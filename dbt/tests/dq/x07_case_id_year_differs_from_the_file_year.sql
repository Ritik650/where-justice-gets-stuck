{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>130000',
    tags=['dq_rule', 'consistency', 'low'],
    meta={'rule_id': 'X07', 'dimension': 'Consistency', 'severity': 'Low', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.13}
) }}
-- X07: Case-ID year differs from the file year
-- Consistency, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. Case IDs are used only for joining.
-- Warns on any failure; errors above a failure rate of 0.13 (130,000 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (TRY_CAST(right(ddl_case_id, 4) AS INTEGER) <> year) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'X07' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
