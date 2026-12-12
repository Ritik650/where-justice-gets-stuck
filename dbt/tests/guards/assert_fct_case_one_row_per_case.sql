-- fct_case must hold exactly one row per source case in every filing year. A join that fans out (a duplicate key in a
-- mapping table) or drops rows would change every count downstream, so this fails the build.
with source as (
    select year, count(*) as source_rows from {{ ref('stg_ddl__cases') }} group by 1
),

built as (
    select year, count(*) as built_rows from {{ ref('fct_case') }} group by 1
)

select coalesce(s.year, b.year) as year, s.source_rows, b.built_rows
from source as s
full outer join built as b on s.year = b.year
where s.source_rows is distinct from b.built_rows
