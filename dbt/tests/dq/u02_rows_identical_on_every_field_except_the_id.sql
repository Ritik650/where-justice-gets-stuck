{{ config(
    severity='error',
    fail_calc='coalesce(max(failure_ppm), 0)',
    warn_if='>0',
    error_if='>270000',
    tags=['dq_rule', 'uniqueness', 'low'],
    meta={'rule_id': 'U02', 'dimension': 'Uniqueness', 'severity': 'Low', 'status': 'Accepted', 'grain': 'set', 'max_rate': 0.27}
) }}
-- U02: Rows identical on every field except the ID
-- Uniqueness, severity Low, status Accepted. Generated from sql/dq_rules.sql by
-- dbt/generate_dq_tests.py; edit the catalogue, not this file.
-- Treatment: Kept. Many are genuine batch filings (one complainant, many cases), which rows alone cannot separate from double entry.
-- Warns on any failure; errors above a failure rate of 0.27 (270,000 per million rows checked).
with rule_result as (
    WITH g AS (
        SELECT state_code, year, count(*) AS n
        FROM {{ ref('stg_ddl__cases') }}
        WHERE date_of_filing IS NOT NULL
        GROUP BY state_code, dist_code, court_no, year, judge_position, type_name, purpose_name, disp_name,
                 date_of_filing, date_of_decision, date_first_list, date_last_list, date_next_list,
                 female_petitioner, female_defendant, female_adv_pet, female_adv_def
        HAVING count(*) > 1
    )
    SELECT state_code, year, sum(n - 1) AS failures FROM g GROUP BY 1, 2
),

scored as (
    select coalesce(sum(failures), 0) as failures, (select count(*) from {{ ref('stg_ddl__cases') }}) as checked
    from rule_result
)

select
    'U02' as rule_id,
    failures,
    checked,
    case when checked > 0 then ceil(1e6 * failures / checked) else 0 end as failure_ppm
from scored
