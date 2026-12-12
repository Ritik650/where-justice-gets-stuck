{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>130000',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L14', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.13}
) }}
-- L14: Case in a court with no Census 2011 population link
-- Linkage, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: The state total keeps the case. District per-lakh figures cannot include it (statewide tribunals).
-- Warns on any failure; errors above a failure rate of 0.13 (130,000 per million rows checked).
with rule_result as (
    SELECT f.state_code, f.year, count(*) AS failures
    FROM {{ ref('fct_case') }} f JOIN {{ ref('dim_district') }} d USING (state_code, dist_code)
    WHERE d.population IS NULL
    GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L14' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
