{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L05', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.0}
) }}
-- L05: Purpose code absent from the purpose key for that year
-- Linkage, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Placed in the 'Not a stage / blank' bar of Q1.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with rule_result as (
    SELECT c.state_code, c.year, count(*) AS failures
    FROM {{ ref('stg_ddl__cases') }} c ANTI JOIN {{ ref('map_purpose') }} k ON c.purpose_name = k.purpose_name AND c.year = k.year
    WHERE c.purpose_name IS NOT NULL
    GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L05' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
