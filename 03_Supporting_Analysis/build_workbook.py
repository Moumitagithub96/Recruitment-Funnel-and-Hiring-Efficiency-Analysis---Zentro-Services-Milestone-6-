"""Build Zentro_Recruitment_Analysis_Workbook.xlsx from the SQL result sets.

Run after run_analysis.py (from the "Projects/Milestone 6" folder):
    python output/03_Supporting_Analysis/build_workbook.py
Every sheet is a verbatim copy of one query's output (query_results/<Qnn>.csv).
"""
from pathlib import Path

import pandas as pd
from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter

HERE = Path(__file__).resolve().parent
RES = HERE / "query_results"
OUT = HERE / "Zentro_Recruitment_Analysis_Workbook.xlsx"

SHEETS = [
    ("01_Baseline_KPIs", "Q22", "Headline KPIs"),
    ("02_Req_Status", "Q21", "Requisitions by status (open / filled / closed / cancelled)"),
    ("03_Funnel_All", "Q25", "Six-stage funnel, all applications"),
    ("04_Funnel_Completed", "Q26", "Funnel, completed requisitions only"),
    ("05_Funnel_Req_Grain", "Q23", "Requisition-grain funnel"),
    ("06_Loss_Reasons", "Q27", "Status and recorded reason at each losing transition"),
    ("07_Major_Dropoff", "Q32", "Major drop-off classification (both tests)"),
    ("08_Dropoff_Sensitivity", "Q33", "Test 2 sensitivity excluding zero-loss step"),
    ("09_Monthly_Funnel", "Q29", "Monthly funnel by application month"),
    ("10_Quarterly_Completed", "Q30", "Quarterly funnel, completed reqs by start quarter"),
    ("11_Yearly_Trend", "Q31", "Year-on-year trend, completed reqs"),
    ("12_Source", "Q36", "Application source performance"),
    ("13_Source_Completed", "Q37", "Source conversion on completed reqs"),
    ("14_Recruiter_Raw", "Q38", "Recruiter performance, unadjusted"),
    ("15_Recruiter_Mix", "Q39", "Recruiter requisition mix"),
    ("16_Recruiter_Adjusted", "Q41", "Recruiter conversion adjusted for mix"),
    ("17_Recruiter_TTF", "Q42", "Recruiter time to fill vs size-band median"),
    ("18_Department", "Q43", "Department performance"),
    ("19_Dept_Completed", "Q44", "Department conversion on completed reqs"),
    ("20_Location", "Q45", "Location performance"),
    ("21_Job_Role", "Q46", "Job role performance"),
    ("22_Excluded_Segments", "Q47", "Segments excluded / low confidence"),
    ("23_Stage_Medians", "Q48", "Median stage durations"),
    ("24_Joined_Journeys", "Q49", "Stage durations for joined candidates"),
    ("25_Interview_Rounds", "Q50", "Timing by interview rounds"),
    ("26_Req_Ageing", "Q51", "Requisition ageing vs 45 days"),
    ("27_Breach_Size_Priority", "Q52", "45-day breach by size and priority"),
    ("28_Plan_vs_Actual", "Q53", "Planned vs actual duration"),
    ("29_DD1_L1_Offers", "Q54", "Deep dive 1 L1: offer outcomes"),
    ("30_DD1_L2_Salary", "Q55", "Deep dive 1 L2: salary gap bands"),
    ("31_DD1_L3_Salary_x_BGV", "Q56", "Deep dive 1 L3: verification within salary band"),
    ("32_DD1_L4_Verification", "Q57", "Deep dive 1 L4: verification outcomes"),
    ("33_DD1_L4b_Cleared_Lost", "Q58", "Deep dive 1 L4b: cleared but not joined"),
    ("34_DD2_L1_45day", "Q59", "Deep dive 2 L1: 45-day performance"),
    ("35_DD2_L2_Size", "Q60", "Deep dive 2 L2: breach by size band"),
    ("36_DD2_L3_Small_Reqs", "Q61", "Deep dive 2 L3: priority/department, <=50 positions"),
    ("37_DD2_L4_Stages", "Q62", "Deep dive 2 L4: final-hire stage decomposition"),
    ("38_DD2_Pace", "Q63", "Deep dive 2: hiring pace"),
    ("39_Prioritisation", "Q64", "Prioritisation matrix"),
    ("40_Data_Quality_Rules", "Q18", "Data quality rule checks"),
    ("41_Duplicates", "Q05", "Duplicate checks"),
    ("42_Key_Checks", "Q08", "Primary/foreign key checks"),
    ("43_Row_Reconciliation", "Q17", "Row counts through preparation"),
    ("44_Funnel_Reconcile", "Q28", "Funnel reconciliation"),
    ("45_Null_Profile", "Q04", "NULL profile"),
    ("46_Status_Values", "Q06", "Status field values"),
    ("47_Date_Ranges", "Q07", "Date ranges"),
]
VALIDATION = ["Q65", "Q66", "Q67", "Q68", "Q69", "Q70"]

HEAD = PatternFill("solid", fgColor="1F3A5F")
HFONT = Font(bold=True, color="FFFFFF")


def write_df(ws, df, start_row):
    for j, col in enumerate(df.columns, 1):
        c = ws.cell(row=start_row, column=j, value=col)
        c.fill, c.font = HEAD, HFONT
        c.alignment = Alignment(wrap_text=True, vertical="top")
    for i, row in enumerate(df.itertuples(index=False), start_row + 1):
        for j, v in enumerate(row, 1):
            ws.cell(row=i, column=j, value=None if pd.isna(v) else v)
    for j, col in enumerate(df.columns, 1):
        width = max([len(str(col))] + [len(str(v)) for v in df.iloc[:, j - 1].head(200)])
        ws.column_dimensions[get_column_letter(j)].width = min(max(width + 2, 10), 55)


def main():
    log = pd.read_csv(RES / "_execution_log.csv").set_index("id")
    wb = Workbook()
    idx = wb.active
    idx.title = "00_Index"
    idx["A1"] = "Zentro Services - Recruitment Funnel and Hiring Efficiency Analysis (supporting workbook)"
    idx["A1"].font = Font(bold=True, size=13)
    idx["A2"] = ("Every sheet is the unedited output of the numbered query in "
                 "output/01_SQL/Zentro_Recruitment_Funnel_Analysis.sql (DuckDB). Applicant names and phone numbers are excluded.")
    rows = []
    for name, qid, title in SHEETS:
        df = pd.read_csv(RES / f"{qid}.csv")
        ws = wb.create_sheet(name)
        ws["A1"] = f"{qid}: {log.loc[qid, 'description']}"
        ws["A1"].font = Font(bold=True)
        write_df(ws, df, 3)
        ws.freeze_panes = "A4"
        rows.append({"sheet": name, "query": qid, "content": title, "rows": len(df)})
    # validation sheet: all six validation queries stacked
    ws = wb.create_sheet("48_Validation")
    ws["A1"] = "Validation suite (Q65-Q70): every row must show expected = actual"
    ws["A1"].font = Font(bold=True)
    frames = []
    for qid in VALIDATION:
        df = pd.read_csv(RES / f"{qid}.csv")
        df.insert(0, "query", qid)
        df["result"] = (df["expected"].astype(float).round(6) == df["actual"].astype(float).round(6)).map({True: "PASS", False: "FAIL"})
        frames.append(df)
    write_df(ws, pd.concat(frames, ignore_index=True), 3)
    rows.append({"sheet": "48_Validation", "query": "Q65-Q70", "content": "Validation checks", "rows": sum(len(f) for f in frames)})
    ws = wb.create_sheet("49_Execution_Log")
    write_df(ws, log.reset_index(), 1)
    rows.append({"sheet": "49_Execution_Log", "query": "all", "content": "Execution status of every statement", "rows": len(log)})
    write_df(idx, pd.DataFrame(rows), 4)
    wb.save(OUT)
    print("saved", OUT, "sheets:", len(wb.sheetnames))


if __name__ == "__main__":
    main()
