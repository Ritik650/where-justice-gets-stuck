{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>280000',
    tags=['dq_rule', 'linkage', 'high'],
    meta={'rule_id': 'L06', 'dimension': 'Linkage', 'severity': 'High', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.28}
) }}
-- L06: Case with no act or section record
-- Linkage, severity High, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept in overall metrics. Shown as 'No act record' in Q3.
-- Warns on any failure; errors above a failure rate of 0.28 (280,000 per million rows checked).
with rule_result as (
    SELECT state_code, year, count(*) AS failures FROM {{ ref('fct_case') }} WHERE NOT has_act_row GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L06' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
