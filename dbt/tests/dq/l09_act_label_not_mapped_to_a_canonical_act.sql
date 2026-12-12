{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>31000',
    tags=['dq_rule', 'linkage', 'low'],
    meta={'rule_id': 'L09', 'dimension': 'Linkage', 'severity': 'Low', 'status': 'Open', 'grain': 'set', 'max_rate': 0.031}
) }}
-- L09: Act label not mapped to a canonical act
-- Linkage, severity Low, status Open. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Shown as 'Other / unmapped' in Q3. The mapping table lists every label for review.
-- Warns on any failure; errors above a failure rate of 0.031 (31,000 per million rows checked).
with rule_result as (
    SELECT state_code, year, count(*) AS failures FROM {{ ref('fct_case') }} WHERE act_canonical = 'Other / unmapped' GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L09' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
