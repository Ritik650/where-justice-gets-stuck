-- Kept as text, exactly as DDL ships it: the mapping rules in int_map_* parse the codes the way pandas does.
select year, type_name, type_name_s, count
from {{ source('ddl', 'type_name_key') }}
