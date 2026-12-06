"""Execute Zentro_Recruitment_Funnel_Analysis.sql statement by statement.

Usage (from the "Projects/Milestone 6" folder):
    python output/03_Supporting_Analysis/run_analysis.py

Each numbered block (S01.., Q01..) is executed in order. Every result set is saved
to output/03_Supporting_Analysis/query_results/<id>.csv and an execution log is
written to query_results/_execution_log.csv. Validation queries (Q65-Q70) must
return expected == actual on every row, otherwise the script exits with an error.
Requires: duckdb, pandas.
"""
import re
import sys
from pathlib import Path

import duckdb
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]          # Projects/Milestone 6
SQL_FILE = ROOT / "output" / "01_SQL" / "Zentro_Recruitment_Funnel_Analysis.sql"
OUT = ROOT / "output" / "03_Supporting_Analysis" / "query_results"
VALIDATION_IDS = {"Q65", "Q66", "Q67", "Q68", "Q69", "Q70"}


def split_blocks(sql_text: str):
    """Return [(id, description, sql)] using the '-- Qnn: description' markers."""
    pattern = re.compile(r"^-- ([SQ]\d{2}): (.*)$", re.MULTILINE)
    marks = list(pattern.finditer(sql_text))
    blocks = []
    for k, m in enumerate(marks):
        end = marks[k + 1].start() if k + 1 < len(marks) else len(sql_text)
        body = sql_text[m.end():end]
        body = re.sub(r"/\*.*?\*/", "", body, flags=re.DOTALL).strip()  # drop section banners
        blocks.append((m.group(1), m.group(2).strip(), body))
    return blocks


def main() -> int:
    import os
    os.chdir(ROOT)                                    # CSV paths in the SQL are relative to ROOT
    OUT.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect()
    log, failures = [], []
    for qid, desc, sql in split_blocks(SQL_FILE.read_text()):
        try:
            rel = con.execute(sql)
            df = rel.df() if rel.description else None
            rows = 0 if df is None else len(df)
            if df is not None:
                df.to_csv(OUT / f"{qid}.csv", index=False)
            status = "OK"
            if qid in VALIDATION_IDS and df is not None:
                bad = df[df["expected"].astype(float).round(6) != df["actual"].astype(float).round(6)]
                if len(bad):
                    status = "VALIDATION FAILED"
                    failures.append((qid, bad.to_dict("records")))
        except Exception as exc:  # report and continue so every failure is visible
            rows, status = 0, f"ERROR: {exc}"
            failures.append((qid, str(exc)))
        log.append({"id": qid, "description": desc, "status": status, "rows_returned": rows})
        print(f"{qid}  {status:<18} rows={rows:<5} {desc}")
    pd.DataFrame(log).to_csv(OUT / "_execution_log.csv", index=False)
    n_q = sum(1 for r in log if r["id"].startswith("Q"))
    n_ok = sum(1 for r in log if r["id"].startswith("Q") and r["status"] == "OK")
    print(f"\nQ-statements executed successfully: {n_ok}/{n_q}")
    if failures:
        print("FAILURES:", failures)
        return 1
    print("All validation checks PASSED.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
