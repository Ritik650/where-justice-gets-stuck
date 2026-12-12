{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>560000',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L10', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.56}
) }}
-- L10: Filed only under a procedural code (CrPC or CPC)
-- Linkage, severity Medium, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept, but the underlying law cannot be identified, so Q3 reports these separately.
-- Warns on any failure; errors above a failure rate of 0.56 (560,000 per million rows checked).
with rule_result as (
    SELECT state_code, year, count(*) AS failures FROM {{ ref('fct_case') }} WHERE act_family IN ('Criminal procedure', 'Civil procedure') GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L10' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
