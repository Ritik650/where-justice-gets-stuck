{{ config(location=out_path('maps/map_disp.parquet')) }}
-- Written to maps/map_disp.parquet, where pipeline/analysis.py, pipeline/quality.py and src/ml read it.
select * from {{ ref('int_map_disp') }}
