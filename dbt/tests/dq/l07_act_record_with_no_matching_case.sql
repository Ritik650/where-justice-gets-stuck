{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>210000',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L07', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.21}
) }}
-- L07: Act record with no matching case
-- Linkage, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Ignored, because all analysis starts from the case table.
-- Warns on any failure; errors above a failure rate of 0.21 (210,000 per million rows checked).
with rule_result as (
    WITH a AS (SELECT substr(ddl_case_id, 1, 2) AS state_code, count(*) AS rows_in_acts FROM {{ ref('stg_ddl__acts_sections') }} GROUP BY 1),
         m AS (SELECT state_code, count(*) AS matched FROM {{ ref('fct_case') }} WHERE has_act_row GROUP BY 1)
    SELECT a.state_code, NULL::INTEGER AS year, a.rows_in_acts - coalesce(m.matched, 0) AS failures, a.rows_in_acts AS checked
    FROM a LEFT JOIN m USING (state_code)
),

scored as (
    select coalesce(sum(failures), 0) as failures, sum(checked) as checked
    from rule_result
)

select
    'L07' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
