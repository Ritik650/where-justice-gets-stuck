-- DDL's link from a case to the postings that filed and decided it. IDs arrive as text such as '1234.0'.
select
    ddl_case_id,
    ddl_filing_judge_id,
    ddl_decision_judge_id,
    try_cast(ddl_filing_judge_id as double) as filing_judge,
    try_cast(ddl_decision_judge_id as double) as decision_judge
from {{ source('ddl', 'judge_case_merge_key') }}
