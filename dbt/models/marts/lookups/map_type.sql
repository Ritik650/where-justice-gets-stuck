{{ config(location=out_path('maps/map_type.parquet')) }}
-- Written to maps/map_type.parquet, where pipeline/analysis.py, pipeline/quality.py and src/ml read it.
select * from {{ ref('int_map_type') }}
