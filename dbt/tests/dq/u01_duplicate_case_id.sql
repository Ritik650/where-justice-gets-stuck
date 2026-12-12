{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'uniqueness', 'high'],
    meta={'rule_id': 'U01', 'dimension': 'Uniqueness', 'severity': 'High', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.0}
) }}
-- U01: Duplicate case ID
-- Uniqueness, severity High, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Only the first row per ID would be kept in the analysis table.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with rule_result as (
    WITH d AS (SELECT ddl_case_id, count(*) AS n, min(state_code) AS state_code, min(year) AS year
               FROM {{ ref('stg_ddl__cases') }} GROUP BY 1 HAVING count(*) > 1)
    SELECT state_code, year, sum(n - 1) AS failures FROM d GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'U01' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
