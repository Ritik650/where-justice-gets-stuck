{{ config(location=out_path('maps/dim_state.parquet')) }}
select * from {{ ref('int_state_population') }}
