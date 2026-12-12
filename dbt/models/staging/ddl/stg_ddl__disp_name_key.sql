-- Kept as text, exactly as DDL ships it: the mapping rules in int_map_* parse the codes the way pandas does.
select year, disp_name, disp_name_s, count
from {{ source('ddl', 'disp_name_key') }}
