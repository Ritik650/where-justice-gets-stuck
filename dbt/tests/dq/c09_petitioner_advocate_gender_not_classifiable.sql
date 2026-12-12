{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>780000',
    tags=['dq_rule', 'completeness', 'low'],
    meta={'rule_id': 'C09', 'dimension': 'Completeness', 'severity': 'Low', 'status': 'Accepted', 'grain': 'case', 'max_rate': 0.78}
) }}
-- C09: Petitioner advocate gender not classifiable
-- Completeness, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Excluded from the denominator of women's share in Q6, and the excluded share is reported.
-- Warns on any failure; errors above a failure rate of 0.78 (780,000 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (coalesce(female_adv_pet, -9999) < 0) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'C09' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
