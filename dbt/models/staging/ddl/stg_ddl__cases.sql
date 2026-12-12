-- One row per case. Columns are already typed by pipeline/load.py; this view only names them for the models below.
select
    ddl_case_id,
    year,
    state_code,
    dist_code,
    court_no,
    judge_position,
    female_petitioner,
    female_defendant,
    female_adv_pet,
    female_adv_def,
    type_name,
    purpose_name,
    disp_name,
    date_of_filing,
    date_of_decision,
    date_first_list,
    date_last_list,
    date_next_list,
    date_parse_failures
from {{ source('ddl', 'cases') }}
