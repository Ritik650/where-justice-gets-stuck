{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>61000',
    tags=['dq_rule', 'linkage', 'low'],
    meta={'rule_id': 'L16', 'dimension': 'Linkage', 'severity': 'Low', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.061}
) }}
-- L16: Case-type label not mapped to a category
-- Linkage, severity Low, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Shown as 'Other / unmapped' in the survival curves.
-- Warns on any failure; errors above a failure rate of 0.061 (61,000 per million rows checked).
with rule_result as (
    SELECT state_code, year, count(*) AS failures FROM {{ ref('fct_case') }} WHERE type_category = 'Other / unmapped' GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'L16' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
