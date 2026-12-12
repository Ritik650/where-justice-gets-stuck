{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>230000',
    tags=['dq_rule', 'linkage', 'medium'],
    meta={'rule_id': 'L12', 'dimension': 'Linkage', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.23}
) }}
-- L12: Filing judge missing from the judge table
-- Linkage, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Excluded from the tenure-based part of Q4.
-- Warns on any failure; errors above a failure rate of 0.23 (230,000 per million rows checked).
with rule_result as (
    SELECT f.state_code, f.year, count(*) FILTER (j.ddl_judge_id IS NULL) AS failures, count(*) AS checked
    FROM {{ ref('fct_case') }} f LEFT JOIN {{ ref('stg_ddl__judges') }} j ON f.filing_judge = j.ddl_judge_id
    WHERE f.has_judge_row
    GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, sum(checked) as checked
    from rule_result
)

select
    'L12' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
