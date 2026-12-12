{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'validity', 'medium'],
    meta={'rule_id': 'L15', 'dimension': 'Validity', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.0}
) }}
-- L15: Judge tenure ends before it starts
-- Validity, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: The judge row is excluded from the tenure-based part of Q4.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with rule_result as (
    SELECT state_code, NULL::INTEGER AS year, count(*) FILTER (end_date < start_date) AS failures, count(*) AS checked
    FROM {{ ref('stg_ddl__judges') }} GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, sum(checked) as checked
    from rule_result
)

select
    'L15' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
