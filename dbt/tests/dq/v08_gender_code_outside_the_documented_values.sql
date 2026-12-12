{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'validity', 'low'],
    meta={'rule_id': 'V08', 'dimension': 'Validity', 'severity': 'Low', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.0}
) }}
-- V08: Gender code outside the documented values
-- Validity, severity Low, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Treated as not classifiable.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where ((female_petitioner NOT IN (-9999, -9998, 0, 1)) OR (female_defendant NOT IN (-9999, -9998, 0, 1))
OR (female_adv_pet NOT IN (-9999, -9998, 0, 1)) OR (female_adv_def NOT IN (-9999, -9998, 0, 1))) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V08' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
