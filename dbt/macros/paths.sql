{#- Where the raw Parquet is read from and where the marts are written. Relative paths resolve from dbt/. -#}
{% macro raw_root() -%}
  {{ return(env_var('WJGS_RAW', '../data/fixture/parquet' if target.name == 'fixture' else '../data/parquet')) }}
{%- endmacro %}

{% macro out_root() -%}
  {{ return(env_var('WJGS_OUT', '../data/fixture/dbt' if target.name == 'fixture' else '../data/parquet')) }}
{%- endmacro %}

{% macro external_root() -%}
  {{ return(env_var('WJGS_EXTERNAL', '../data/fixture/external' if target.name == 'fixture' else '../data/external')) }}
{%- endmacro %}

{% macro raw_parquet(rel) -%}
  read_parquet('{{ raw_root() }}/{{ rel }}')
{%- endmacro %}

{% macro reference_csv(file) -%}
  read_csv('{{ external_root() }}/{{ file }}', header = true, all_varchar = true)
{%- endmacro %}

{% macro out_path(rel) -%}
  {{ return(out_root() ~ '/' ~ rel) }}
{%- endmacro %}

{#- The shared dates, as DATE literals. -#}
{% macro analysis_cutoff() -%}DATE '{{ var("analysis_cutoff") }}'{%- endmacro %}
{% macro collection_end() -%}DATE '{{ var("collection_end") }}'{%- endmacro %}
