{{ config(
    materialized='parquet_partitions',
    location=out_path('fact_case'),
    partition_by='year',
    partition_values_from='stg_ddl__cases',
    options={'compression': 'zstd', 'row_group_size': 1000000}
) }}
-- One row per case with the fields every question needs, written as Parquet partitioned by filing year
-- (fact_case/year=2010/ ... year=2018/). It deliberately has no case ID: nothing downstream needs one, and it keeps
-- the table small and free of anything that identifies a case. Case IDs stay in the raw Parquet.
--
-- Joins use the full ID. The last four digits of ddl_case_id often differ from the filing year, so they cannot be
-- used to narrow the join: an early version did that and lost about 4M links. The guard test
-- assert_fct_case_one_row_per_case fails the build if any join fans out or drops a case.
--
-- The parquet_partitions materialization (macros/materializations/) runs this query once per filing year, so each
-- year's joins fit in memory and stream straight to that year's file.
with acts as (
    select ddl_case_id, act, section, criminal, 1 as act_rows
    from {{ ref('stg_ddl__acts_sections') }}
),

judge_links as (
    select ddl_case_id, filing_judge, decision_judge
    from {{ ref('stg_ddl__judge_case_merge') }}
)

select
    c.year, c.state_code, c.dist_code, c.court_no, c.judge_position,
    c.date_of_filing, c.date_of_decision, c.date_first_list, c.date_last_list, c.date_next_list,
    c.female_petitioner, c.female_defendant, c.female_adv_pet, c.female_adv_def,
    coalesce(t.type_category, 'Other / unmapped') as type_category,
    coalesce(p.stage, '11 Not a stage / blank') as stage,
    coalesce(d.disp_group, 'Missing') as disp_group,
    lower(trim(d.disp_name_s)) as disp_label,
    a.act, a.section, a.criminal,
    coalesce(ma.act_canonical, case when a.act_rows is null then 'No act record' else 'Blank or unusable label' end) as act_canonical,
    coalesce(ma.act_family, 'Unknown') as act_family,
    a.act_rows is not null as has_act_row,
    j.filing_judge, j.decision_judge,
    j.ddl_case_id is not null as has_judge_row
from {{ ref('stg_ddl__cases') }} as c
left join acts as a using (ddl_case_id)
left join judge_links as j using (ddl_case_id)
left join {{ ref('map_type') }} as t on c.type_name = t.type_name and c.year = t.year
left join {{ ref('map_purpose') }} as p on c.purpose_name = p.purpose_name and c.year = p.year
left join {{ ref('map_disp') }} as d on c.disp_name = d.disp_name and c.year = d.year
left join {{ ref('map_act') }} as ma on a.act = ma.act
