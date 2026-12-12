{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'validity', 'medium'],
    meta={'rule_id': 'V02', 'dimension': 'Validity', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'case', 'max_rate': 0.0}
) }}
-- V02: Filing date outside the file's year
-- Validity, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept in counts by file year. Excluded from durations when the filing date falls outside 2010-2018.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with scored as (
    select
        count(*) filter (where TRUE) as checked,
        count(*) filter (where (date_part('year', date_of_filing) <> year) and (TRUE)) as failures
    from {{ ref('int_dq_case') }}
)

select
    'V02' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
