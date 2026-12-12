{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L03', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.0}
) }}
-- L03: Court code absent from the court key
-- Linkage, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. Court names are not used in the headline metrics.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with rule_result as (
    SELECT f.state_code, f.year, count(*) AS failures
    FROM {{ ref('fct_case') }} f ANTI JOIN (SELECT DISTINCT state_code, dist_code, court_no FROM {{ ref('stg_ddl__court_key') }}) k
         USING (state_code, dist_code, court_no)
    GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L03' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
