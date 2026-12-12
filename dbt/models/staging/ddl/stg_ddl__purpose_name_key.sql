-- Kept as text, exactly as DDL ships it: the mapping rules in int_map_* parse the codes the way pandas does.
select year, purpose_name, purpose_name_s, count
from {{ source('ddl', 'purpose_name_key') }}
