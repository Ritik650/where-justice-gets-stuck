{{ config(location=out_path('maps/dim_district.parquet')) }}
select * from {{ ref('int_geography') }}
