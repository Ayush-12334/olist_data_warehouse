"""Load one Olist CSV into bronze as-is, with load metadata. Safe to re-run (idempotent)."""
import argparse
import hashlib
from os import path
from pathlib import Path
import re
import time
from datetime import datetime, timezone
from ingestion.utils.control import ensure_control_tables_exist, log_run
import pandas as pd
from sqlalchemy import inspect, table, text
from ingestion.utils.db import get_engine
import sys

RAW_DIR=Path("data/raw/olist")

def file_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()



def table_name_from_file(path: Path) -> str:
    """
    Take the csv file name and convert it into a table name
    """
    name=re.sub(r"^olist_","",path.stem.lower())
    name=re.sub(r"_dataset$","",name)
    return re.sub(r"[^a-z0-9_]+","_",name)


def load_csv_to_bronze(engine, path: Path, table: str) -> int:
    """Load one CSV into the bronze schema and record the run in etl_control.run_log."""
    started_at = datetime.now(timezone.utc)
    t0 = time.time()
    batch_id = None
    try:
        batch_id = f"{table}_{file_sha256(path)[:12]}"
        df = pd.read_csv(path, dtype=str)
        df["_ingested_at"] = pd.Timestamp.now(tz="UTC")
        df["_source_file"] = path.name
        df["_batch_id"] = batch_id

        with engine.begin() as conn:
            if inspect(conn).has_table(table, schema="bronze"):
                conn.execute(
                    text(f"DELETE FROM bronze.{table} WHERE _source_file = :f"),
                    {"f": path.name},
                )
            df.to_sql(table, conn, schema="bronze", if_exists="append",
                      index=False, chunksize=10_000)

        log_run(engine, table, batch_id, started_at, datetime.now(timezone.utc),
                time.time() - t0, len(df), "success")
        return len(df)
    except Exception as e:
        log_run(engine, table, batch_id, started_at, datetime.now(timezone.utc),
                time.time() - t0, 0, "failed", str(e)[:500])
        raise


def main():

    files=list(RAW_DIR.glob("*.csv"))
    if not files:
        print(f"No csv files found in {RAW_DIR}. Existing.")
        return 1
    engine=get_engine()
    ensure_control_tables_exist(engine)   

    failed = 0
    for path in files:
        
        table = table_name_from_file(path)
        try:
            rows = load_csv_to_bronze(engine, path, table)
            print(f"Loaded {rows} rows from {path.name} into bronze.{table}")
        except Exception as e:
            failed += 1
            print(f"FAILED {path.name}: {e}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
