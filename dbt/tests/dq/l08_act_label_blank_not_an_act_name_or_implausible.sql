{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>36000',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L08', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.036}
) }}
-- L08: Act label blank, not an act name, or implausible
-- Linkage, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Shown as its own group in Q3 and never forced into a real act.
-- Warns on any failure; errors above a failure rate of 0.036 (36,000 per million rows checked).
with rule_result as (
    SELECT state_code, year, count(*) AS failures FROM {{ ref('fct_case') }} WHERE has_act_row AND act_family = 'Unknown' GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L08' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
