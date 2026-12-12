-- Kept as text, exactly as DDL ships it: the mapping rules in int_map_* parse the codes the way pandas does.
select act, act_s, count
from {{ source('ddl', 'act_key') }}
