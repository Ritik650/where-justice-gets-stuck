{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L04', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.0}
) }}
-- L04: Case-type code absent from the type key for that year
-- Linkage, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Placed in the 'Other / unmapped' case category.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with rule_result as (
    SELECT c.state_code, c.year, count(*) AS failures
    FROM {{ ref('stg_ddl__cases') }} c ANTI JOIN {{ ref('map_type') }} k ON c.type_name = k.type_name AND c.year = k.year
    WHERE c.type_name IS NOT NULL
    GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L04' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
