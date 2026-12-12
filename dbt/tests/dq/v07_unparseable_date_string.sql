{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>4200',
    tags=['dq_rule', 'validity', 'medium'],
    meta={'rule_id': 'V07', 'dimension': 'Validity', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.0042}
) }}
-- V07: Unparseable date string
-- Validity, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: The value is stored as NULL at load.
-- Warns on any failure; errors above a failure rate of 0.0042 (4,200 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (date_parse_failures > 0) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V07' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
