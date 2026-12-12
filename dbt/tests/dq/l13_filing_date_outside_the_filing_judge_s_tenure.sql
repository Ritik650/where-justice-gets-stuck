{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>0',
    tags=['dq_rule', 'consistency', 'medium'],
    meta={'rule_id': 'L13', 'dimension': 'Consistency', 'severity': 'Medium', 'status': 'Mitigated', 'grain': 'set', 'max_rate': 0.0}
) }}
-- L13: Filing date outside the filing judge's tenure
-- Consistency, severity Medium, status Mitigated. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Excluded from the tenure-based part of Q4.
-- Warns on any failure; errors above a failure rate of 0 (0 per million rows checked).
with rule_result as (
    SELECT f.state_code, f.year,
           count(*) FILTER (f.date_of_filing < j.start_date OR f.date_of_filing > j.end_date) AS failures,
           count(*) AS checked
    FROM {{ ref('fct_case') }} f JOIN {{ ref('stg_ddl__judges') }} j ON f.filing_judge = j.ddl_judge_id
    GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, sum(checked) as checked
    from rule_result
)

select
    'L13' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
