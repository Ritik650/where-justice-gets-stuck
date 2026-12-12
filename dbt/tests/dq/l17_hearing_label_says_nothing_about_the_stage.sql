{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>110000',
    tags=['dq_rule', 'linkage', 'low'],
    meta={'rule_id': 'L17', 'dimension': 'Linkage', 'severity': 'Low', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.11}
) }}
-- L17: Hearing label says nothing about the stage
-- Linkage, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Shown as 'Not a stage / blank' in Q1 and never spread across real stages.
-- Warns on any failure; errors above a failure rate of 0.11 (110,000 per million rows checked).
with rule_result as (
    SELECT state_code, year, count(*) AS failures FROM {{ ref('fct_case') }} WHERE stage = '11 Not a stage / blank' GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L17' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
