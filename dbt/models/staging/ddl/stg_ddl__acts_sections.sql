select
    ddl_case_id,
    act,
    section,
    bailable_ipc,
    number_sections_ipc,
    criminal
from {{ source('ddl', 'acts_sections') }}
