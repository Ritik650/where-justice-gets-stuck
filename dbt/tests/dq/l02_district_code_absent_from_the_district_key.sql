{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>520',
    tags=['dq_rule', 'linkage', 'high'],
    meta={'rule_id': 'L02', 'dimension': 'Linkage', 'severity': 'High', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.00052}
) }}
-- L02: District code absent from the district key
-- Linkage, severity High, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: The case stays in state totals and drops out of district views.
-- Warns on any failure; errors above a failure rate of 0.00052 (520 per million rows checked).
with rule_result as (
    SELECT f.state_code, f.year, count(*) AS failures
    FROM {{ ref('fct_case') }} f ANTI JOIN {{ ref('dim_district') }} k USING (state_code, dist_code)
    GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L02' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
