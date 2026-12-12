"""Step 2: build the analysis tables with dbt (dbt/), then run its tests.

    python -I pipeline/transform.py             dbt build on data/parquet: models, 48 rule tests, guards
    python -I pipeline/transform.py --fixture   the same on the synthetic fixture, into data/fixture/dbt
    python -I pipeline/transform.py docs        lineage docs as one static page, copied to site/dbt-docs/index.html

dbt reads the typed Parquet that pipeline/load.py writes and writes back Parquet that the later steps read:
maps/map_{act,type,purpose,disp}.parquet, maps/dim_{district,state}.parquet and fact_case/year=YYYY/*.parquet.
A rule test that finds known, documented failures warns; one above its ceiling, or a broken guard, stops the build.
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import DERIVED, EXTERNAL, MART, OUTPUTS, PARQUET, ROOT, TMP  # noqa: E402

DBT_DIR = ROOT / "dbt"
FIXTURE = ROOT / "data" / "fixture"


def dbt_env(fixture: bool = False) -> dict[str, str]:
    """Absolute paths for dbt and the pipeline scripts, so both read and write the same files."""
    if fixture:
        paths = {"WJGS_RAW": FIXTURE / "parquet", "WJGS_OUT": FIXTURE / "dbt", "WJGS_EXTERNAL": FIXTURE / "external",
                 "WJGS_MART": FIXTURE / "mart", "WJGS_OUTPUTS": FIXTURE / "outputs", "WJGS_DBT_DB": FIXTURE / "wjgs_dbt.duckdb",
                 "WJGS_TMP": FIXTURE / "tmp"}
        target = "fixture"
    else:
        paths = {"WJGS_RAW": PARQUET, "WJGS_OUT": DERIVED, "WJGS_EXTERNAL": EXTERNAL, "WJGS_MART": MART,
                 "WJGS_OUTPUTS": OUTPUTS, "WJGS_DBT_DB": TMP / "wjgs_dbt.duckdb", "WJGS_TMP": TMP}
        target = "full"
    env = {k: Path(v).resolve().as_posix() for k, v in paths.items()}
    return env | {"WJGS_TARGET": target, "WJGS_ROOT": ROOT.as_posix()}


def prepare_folders(env: dict[str, str]) -> None:
    """DuckDB writes files but does not create folders, so make the ones the marts and the spill files go to."""
    for folder in (Path(env["WJGS_OUT"]) / "maps", Path(env["WJGS_TMP"]), Path(env["WJGS_DBT_DB"]).parent):
        folder.mkdir(parents=True, exist_ok=True)


def dbt(*args: str, fixture: bool = False) -> None:
    exe = shutil.which("dbt", path=str(Path(sys.executable).parent)) or shutil.which("dbt")
    if not exe:
        sys.exit("dbt is not installed: pip install -r requirements.txt")
    env = {**os.environ, **dbt_env(fixture)}
    prepare_folders(env)
    cmd = [exe, *args, "--profiles-dir", str(DBT_DIR), "--project-dir", str(DBT_DIR)]
    print("$ " + " ".join(cmd[0:1] + list(args)) + f"   (target {env['WJGS_TARGET']})", flush=True)
    subprocess.run(cmd, cwd=DBT_DIR, env=env, check=True)


def docs(fixture: bool = False) -> Path:
    """dbt docs generate --static, then copy the one-file site to site/dbt-docs/ for publish_site.py.

    The compiled SQL in the docs shows the Parquet paths, so they are made relative to dbt/ first: the published page
    should not carry the folder layout of whichever machine built it.
    """
    dbt("docs", "generate", "--static", fixture=fixture)
    page = DBT_DIR / "target" / "static_index.html"
    text = page.read_text(encoding="utf8")
    for root in {dbt_env(fixture)["WJGS_ROOT"], ROOT.as_posix(), str(ROOT), str(ROOT).replace("\\", "\\\\")}:
        text = text.replace(root + "/data", "../data").replace(root, "..")
    out = ROOT / "site" / "dbt-docs" / "index.html"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf8")
    print(f"wrote {out.relative_to(ROOT)} ({out.stat().st_size / 1e6:.1f} MB)", flush=True)
    return out


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("command", nargs="?", default="build", choices=["build", "docs", "parse"])
    ap.add_argument("--fixture", action="store_true", help="run on the synthetic fixture in data/fixture")
    a = ap.parse_args()
    if a.command == "docs":
        docs(fixture=a.fixture)
    else:
        dbt(a.command, fixture=a.fixture)


if __name__ == "__main__":
    main()
