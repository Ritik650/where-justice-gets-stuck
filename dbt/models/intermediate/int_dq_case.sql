{{ config(materialized="view") }}

-- The case table as the case-grain data-quality rules see it: every case row, its outcome group, and the shared dates.
-- pipeline/quality.py builds the same view (v_dq_case) for its state-by-year breakdown, and
-- tests/test_dbt_project.py checks that the two agree on every rule.
select
    c.*,
    coalesce(d.disp_group, 'Missing') as disp_group,
    c.date_of_decision is not null as decided,
    {{ collection_end() }} as collection_end,
    {{ analysis_cutoff() }} as analysis_cutoff,
    -- Plain dates, because one raw value has a year above two million and cannot become a timestamp.
    ({{ collection_end() }} + interval 5 year)::date as collection_end_plus_5y,
    ({{ analysis_cutoff() }} - interval 2 year)::date as cutoff_minus_2y
from {{ ref('stg_ddl__cases') }} as c
left join {{ ref('map_disp') }} as d
    on c.disp_name = d.disp_name and c.year = d.year
