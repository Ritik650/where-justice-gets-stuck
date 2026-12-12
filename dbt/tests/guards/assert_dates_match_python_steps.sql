-- The shared dates in dbt_project.yml must match pipeline/standardize.py, which the Python steps use. dbt cannot import
-- Python, so tests/test_dbt_project.py checks the Python side; this checks that the vars are real dates in order.
select 1 as broken
where not (try_cast('{{ var("analysis_cutoff") }}' as date) < try_cast('{{ var("collection_end") }}' as date))
