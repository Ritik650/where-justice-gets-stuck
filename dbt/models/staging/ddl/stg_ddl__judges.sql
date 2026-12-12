-- One row per judge posting. The judge table writes dates as DD-MM-YYYY, unlike the case table.
select
    try_cast(ddl_judge_id as double) as ddl_judge_id,
    state_code,
    dist_code,
    court_no,
    judge_position,
    try_cast(female_judge as integer) as female_judge,
    try_strptime(start_date, '%d-%m-%Y')::date as start_date,
    try_strptime(end_date, '%d-%m-%Y')::date as end_date
from {{ source('ddl', 'judges_clean') }}
