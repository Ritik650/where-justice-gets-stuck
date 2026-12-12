{#-
  parquet_partitions: write a model as hive-partitioned Parquet, one file per partition value, with a view on top.

  dbt-duckdb's external materialization first inserts the whole result into a table in the DuckDB file, then copies
  it out with PARTITION_BY, which sends every row of a partition through one file writer: a year of fct_case took
  114 seconds that way and 29 as a plain COPY. This streams one plain COPY per partition instead, as the pre-dbt
  standardize step did, and each partition's joins fit in memory.

  config:
    location               the folder to write: <location>/<partition_by>=<value>/data_0.parquet
    partition_by           the partition column; like DuckDB's own partitioned write, it lives in the folder name
    partition_values_from  a model this one refs; its distinct values of partition_by are the partitions, so a new
                           value in the source gets its own folder without any edit here
    options                Parquet writer options, such as compression and row_group_size
-#}
{% materialization parquet_partitions, adapter='duckdb' %}
  {%- set location = config.require('location') -%}
  {%- set column = config.require('partition_by') -%}
  {%- set source = ref(config.require('partition_values_from')) -%}
  {%- set writer = ['format parquet'] -%}
  {%- for key, value in config.get('options', {}).items() -%}
    {%- do writer.append(key ~ ' ' ~ value) -%}
  {%- endfor -%}

  {%- set target_relation = this.incorporate(type='view') -%}
  {%- set existing_relation = load_cached_relation(this) -%}
  {%- set intermediate_relation = make_intermediate_relation(target_relation, suffix='__dbt_int') -%}
  {%- set backup_type = 'view' if existing_relation is none else existing_relation.type -%}
  {%- set backup_relation = make_backup_relation(target_relation, backup_type) -%}
  {{ drop_relation_if_exists(load_cached_relation(intermediate_relation)) }}
  {{ drop_relation_if_exists(load_cached_relation(backup_relation)) }}

  {{ run_hooks(pre_hooks, inside_transaction=False) }}
  {{ run_hooks(pre_hooks, inside_transaction=True) }}

  {%- set partitions = run_query(
      'select ' ~ column ~ ' as value, any_value(typeof(' ~ column ~ ')) as type from ' ~ source ~ ' group by 1 order by 1'
  ).rows -%}
  {%- if partitions | length == 0 -%}
    {{ exceptions.raise_compiler_error('parquet_partitions: ' ~ source ~ ' has no rows to partition by ' ~ column) }}
  {%- endif -%}

  {#- A COPY with OVERWRITE and no rows empties a folder, creating it if needed: a re-run leaves no stale file
      behind, and the same statement makes each partition's folder, which a plain COPY to a file will not. -#}
  {% call statement('clear_location') -%}
    copy (select 1 as k, 1 as v where false) to '{{ location }}' (format parquet, partition_by k, overwrite true)
  {%- endcall %}
  {% for row in partitions %}
    {%- if row['value'] is none -%}
      {{ exceptions.raise_compiler_error('parquet_partitions: ' ~ source ~ ' has rows with no ' ~ column) }}
    {%- endif -%}
    {%- set folder = location ~ '/' ~ column ~ '=' ~ row['value'] -%}
    {% call statement('make_folder_' ~ loop.index) -%}
      copy (select 1 as k, 1 as v where false) to '{{ folder }}' (format parquet, partition_by k, overwrite true)
    {%- endcall %}
    {% call statement('write_partition_' ~ loop.index) -%}
      copy (
        select * exclude ({{ column }}) from (
          {{ compiled_code }}
        ) as model
        where {{ column }} = '{{ row['value'] }}'
      ) to '{{ folder }}/data_0.parquet' ({{ writer | join(', ') }})
    {%- endcall %}
  {% endfor %}

  {#- The partition column comes back from the folder name, typed as in the source and put first again. -#}
  {% call statement('main') -%}
    create or replace view {{ intermediate_relation }} as
    select {{ column }}, * exclude ({{ column }})
    from read_parquet(
      '{{ location }}/*/*.parquet', hive_partitioning = true, hive_types = {'{{ column }}': {{ partitions[0]['type'] }}}
    )
  {%- endcall %}

  {% if existing_relation is not none %}
    {{ adapter.rename_relation(existing_relation, backup_relation) }}
  {% endif %}
  {{ adapter.rename_relation(intermediate_relation, target_relation) }}

  {{ run_hooks(post_hooks, inside_transaction=True) }}
  {% do persist_docs(target_relation, model) %}
  {{ adapter.commit() }}
  {{ drop_relation_if_exists(backup_relation) }}
  {{ run_hooks(post_hooks, inside_transaction=False) }}

  {{ return({'relations': [target_relation]}) }}
{% endmaterialization %}
