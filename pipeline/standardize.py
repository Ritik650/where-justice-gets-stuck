"""Reference rules for the transform layer: label mappings, geography and the shared dates.

dbt builds the analysis tables (see dbt/ and pipeline/transform.py). The parts that are easier to read in Python than
in SQL live here as pure functions, frame in and frame out, and dbt's Python models call them:

    mapping_frame()     raw act, purpose, case-type or disposition key -> one row per raw label with its category
    geography_frames()  DDL district and state keys + Census 2011 -> dim_district and dim_state

Nothing here reads or writes files, so the same rules run on the full data, on the fixture and in the tests.
"""
from __future__ import annotations

import mappings as M
import pandas as pd

# Every case is treated as open on this date unless it was decided by then. Recorded decisions fall by about
# 90% in early 2019 because only some courts were collected again later, so without one shared date those
# courts would look faster than the rest. See docs/methods.md.
ANALYSIS_CUTOFF = "2018-12-31"
# No genuine record can be later than this: the last-hearing dates stop in late 2020.
COLLECTION_END = "2020-12-31"

STATE_DISPLAY = {
    "Orissa": "Odisha",
    "Diu and Daman": "Daman and Diu",
    "DNH at Silvasa": "Dadra and Nagar Haveli",
}
# Mumbai's courts serve the island city and the suburbs together, and DDL has one court district for both,
# so the two census districts are measured as one unit. Otherwise the per-lakh rate would be about 4x too high.
CENSUS_UNIT_MERGE = {518: 519}
# DDL's own crosswalk links Delhi's "South East" to "South West". It was carved out of South.
CROSSWALK_FIXES = {("26", "South East"): "South"}

# key table -> (code column, label column, category column(s), mapping function)
MAPPINGS = {
    "act": ("act", "act_s", ("act_canonical", "act_family"), M.map_act),
    "purpose": ("purpose_name", "purpose_name_s", ("stage",), M.map_stage),
    "type": ("type_name", "type_name_s", ("type_category",), M.map_type),
    "disp": ("disp_name", "disp_name_s", ("disp_group",), M.map_disposition),
}


def mapping_frame(kind: str, key: pd.DataFrame) -> pd.DataFrame:
    """Map every raw label of one DDL key table to its standard category.

    The act key has one row per act code. The other three are keyed on code and year, because DDL reuses codes for
    different labels in different years.
    """
    code, label, outputs, fn = MAPPINGS[kind]
    df = key.copy()
    mapped = [fn(x if isinstance(x, str) else None) for x in df[label]]
    if len(outputs) == 2:
        df[outputs[0]] = [m[0] for m in mapped]
        df[outputs[1]] = [m[1] for m in mapped]
    else:
        df[outputs[0]] = mapped
    df[code] = pd.to_numeric(df[code], errors="coerce").astype("Int64")
    if kind == "act":
        df = df.dropna(subset=[code])
        df["declared_count"] = pd.to_numeric(df.pop("count"), errors="coerce")
        return df[[code, label, *outputs, "declared_count"]].reset_index(drop=True)
    df["year"] = pd.to_numeric(df["year"], errors="coerce").astype("Int64")
    df = df.dropna(subset=[code, "year"])
    return df[["year", code, label, "count", *outputs]].reset_index(drop=True)


def geography_frames(census_raw: pd.DataFrame, district_key: pd.DataFrame, state_key: pd.DataFrame,
                     overrides: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame]:
    """Link each DDL district to a Census 2011 population unit, and sum the units reached by each state."""
    census = census_raw[["District code", "State name", "District name", "Population"]].copy()
    census.columns = ["pc11_id", "census_state", "census_district", "population"]
    census["pc11_id"] = census["pc11_id"].astype(int)
    census["population"] = census["population"].astype("int64")
    by_name = {(s, d): i for s, d, i in zip(census.census_state, census.census_district, census.pc11_id)}

    key = district_key.copy()
    # A few codes appear twice with different spellings. The later year's spelling is the corrected one.
    key = key.sort_values("year").drop_duplicates(["state_code", "dist_code"], keep="last")
    key["pc11_id"] = pd.to_numeric(key["pc11_district_id"], errors="coerce").astype("Int64")
    key["link_type"] = key["pc11_id"].map(lambda v: "ddl_crosswalk" if pd.notna(v) else None)

    over = overrides.fillna("")
    for row in over.itertuples():
        mask = (key.state_code == row.state_code) & (key.dist_code == row.dist_code)
        if not mask.any():
            raise ValueError(f"override refers to an unknown district: {row}")
        key.loc[mask, "link_type"] = row.link_type
        if row.link_type == "non_territorial":
            key.loc[mask, "pc11_id"] = pd.NA
            continue
        code = by_name.get((row.census_state, row.census_district))
        if code is None:
            raise ValueError(f"override names an unknown census district: {row}")
        key.loc[mask, "pc11_id"] = code
    for (state, name), census_name in CROSSWALK_FIXES.items():
        mask = (key.state_code == state) & (key.district_name == name)
        if not mask.any():
            continue  # the fixture has no Delhi
        code = census.loc[(census.census_district == census_name) & (census.census_state == "NCT OF DELHI"), "pc11_id"]
        key.loc[mask, "pc11_id"] = int(code.iloc[0])
        key.loc[mask, "link_type"] = "carved_after_2011"

    census["unit_id"] = census["pc11_id"].map(lambda i: CENSUS_UNIT_MERGE.get(i, i))
    units = (
        census.groupby("unit_id")
        .agg(unit_population=("population", "sum"), unit_name=("census_district", "first"),
             census_state=("census_state", "first"))
        .reset_index()
    )
    key["unit_id"] = key["pc11_id"].map(lambda i: CENSUS_UNIT_MERGE.get(int(i), int(i)) if pd.notna(i) else pd.NA)
    key["unit_id"] = key["unit_id"].astype("Int64")
    dim = key.merge(units, how="left", on="unit_id")
    dim = dim[["state_code", "dist_code", "state_name", "district_name", "pc11_id", "unit_id", "unit_name",
               "unit_population", "census_state", "link_type"]]
    dim["state_name"] = dim["state_name"].replace(STATE_DISPLAY)
    dim = dim.rename(columns={"unit_population": "population"}).reset_index(drop=True)

    st = state_key[["state_code", "state_name"]].drop_duplicates()
    st["state_name"] = st["state_name"].replace(STATE_DISPLAY)
    st = st.drop_duplicates("state_code")
    # State population sums the unique census units reached by the state's DDL districts.
    pop = (dim.dropna(subset=["unit_id"]).drop_duplicates(["state_code", "unit_id"])
           .groupby("state_code")["population"].sum().reset_index())
    st = st.merge(pop, how="left", on="state_code").reset_index(drop=True)
    return dim, st
