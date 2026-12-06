# Recruitment Funnel and Hiring Efficiency Analysis - Zentro Services (Milestone 6)

## Project overview

This project measures how efficiently Zentro Services turns requisitions into actual joins. It follows the journey from requisition to application, interview, selection, offer and joining, and answers eight business questions: where candidates are lost, where time goes, which sources and recruiters perform, whether salary gaps and verification explain offer losses, and why requisitions miss the 45-day target. The whole analysis runs in SQL, and every number in the presentation traces to a numbered query.

**Headline results**

- 32.43% of 200,355 applications ended in an actual join (37.67% on completed requisitions).
- Two stages are major drop-offs, and together they account for 86.5% of all losses: application to interview (72,065 lost, 53.2% of losses) and offer to joining (45,083 lost, 33.3%).
- On completed requisitions, verification decides joining. Offers with background and documents cleared joined at 94.0%; the other 21,229 offers produced no joins. Offers more than 5% below the candidate's expected salary joined at 55.4%, against 97.7% for offers 5% or more above.
- 20.5% of completed requisitions exceeded 45 days, and the rate climbs with headcount: 8.5% of requisitions with 1–20 positions, 100% of those with 200+.
- Source and recruiter differences largely disappear once requisition mix is controlled.

## Submission files

| | File | Purpose |
|---|---|---|
| **Primary** | `01_SQL/Zentro_Recruitment_Funnel_Analysis.sql` | Complete analysis: 3 load statements and 70 numbered queries in sections A–K |
| **Primary** | `02_Presentation/Zentro_Recruitment_Funnel_Analysis_Final_Presentation.pdf` | Final 25-slide presentation |
| Editable | `02_Presentation/Zentro_Recruitment_Funnel_Analysis_Final_Presentation.pptx` | Same deck; all charts are native, editable PowerPoint charts |
| Supporting | `03_Supporting_Analysis/Zentro_Recruitment_Analysis_Workbook.xlsx` | 50 sheets; each holds the unedited output of one query, plus validation and execution log |
| Supporting | `03_Supporting_Analysis/Zentro_Data_Dictionary.md` | Every source column (type, NULLs, meaning) and every derived table |
| Supporting | `03_Supporting_Analysis/Zentro_Data_Quality_Report.md` | Structural checks, sequence checks and 15 documented issues with their handling (this is the Phase 1 data quality report) |
| Supporting | `03_Supporting_Analysis/Zentro_Methodology_and_Stage_Definitions.md` | Grain, stage definitions, metric definitions, segment rules, recruiter adjustment, median method |
| Reproducibility | `03_Supporting_Analysis/run_analysis.py` | Executes the SQL file statement by statement and writes `query_results/` |
| Reproducibility | `03_Supporting_Analysis/build_workbook.py` | Builds the workbook from `query_results/` |
| Reproducibility | `03_Supporting_Analysis/build_deck.js` | Builds the PPTX from `query_results/` |
| Evidence | `03_Supporting_Analysis/query_results/` | One CSV per query (Q01–Q70) and `_execution_log.csv` |

## Dataset inventory

Source folder: `Projects/Milestone 6/data/`. The original CSV files were read only and never modified.

| File | Rows | Columns | Grain / key | Notes |
|---|---|---|---|---|
| Fact_Requisition.csv | 1,800 | 24 | Requisition / `Job_ID` | Status: Filled 972, Closed 417, Open 267, Cancelled 144. Start dates run Jan 2024 – Dec 2026 |
| Fact_Interview.csv | 200,355 | 32 | Application / `Candidate_ID` (unique per row); FK `Job_ID` | Holds the full journey: source, interview, selection, offer, salary, verification, training and joining |
| Dim_Calendar.csv | 1,096 | 13 | Date | 2024-01-01 to 2026-12-31 |

Total: 203,251 records analysed.

## Database and SQL dialect

DuckDB (Python package 2.0.1), DuckDB SQL dialect, which is PostgreSQL-compatible. No database was configured in the project, so a local DuckDB session keeps the analysis reproducible without a server. Medians use `PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ...)`, cross-checked against an exact `ROW_NUMBER()` median in Q69.

## How to reproduce

From the `Projects/Milestone 6` folder:

```bash
pip install duckdb pandas openpyxl
```

```bash
python output/03_Supporting_Analysis/run_analysis.py
```

```bash
python output/03_Supporting_Analysis/build_workbook.py
```

```bash
npm install pptxgenjs && node output/03_Supporting_Analysis/build_deck.js
```

The SQL also runs directly in the DuckDB command-line client:

```bash
duckdb < output/01_SQL/Zentro_Recruitment_Funnel_Analysis.sql
```

The PDF was exported from the PPTX with LibreOffice (`soffice --headless --convert-to pdf`).

## Execution order inside the SQL file

| Section | Queries | Content |
|---|---|---|
| Setup | S01–S03 | Load the three CSVs as text |
| A. Data exploration | Q01–Q09 | Tables, counts, schemas, NULLs, duplicates, statuses, date ranges, key and cardinality checks |
| B. Data preparation | Q10–Q19 | Type conversion, clean requisition and application tables, interview/offer/post-offer aggregation, unified journey, row reconciliation, data-quality rules, stage nesting |
| C. Funnel baseline | Q20–Q22 | Requisition outcome table, status breakdown, headline KPIs |
| D. End-to-end funnel | Q23–Q28 | Requisition-grain funnel, consolidated six-stage funnel, completed-requisition funnel, loss reasons, reconciliation |
| E. Funnel over time | Q29–Q31 | Monthly, quarterly and yearly trends |
| F. Major drop-off | Q32–Q33 | Both thresholds plus a sensitivity check |
| G. Segment analysis | Q34–Q47 | Source, recruiter (raw, mix, adjusted, time to fill), department, location, job role, excluded segments |
| H. Speed and time | Q48–Q53 | Stage medians, joined-journey durations, interview rounds, ageing, 45-day breach by size and priority, plan vs actual |
| I. Deep dives | Q54–Q63 | (1) Offer → salary gap → verification → joining; (2) 45-day misses → size → priority/department → stage decomposition |
| J. Prioritisation | Q64 | Findings scored by loss volume, loss rate and controllability |
| K. Validation | Q65–Q70 | 24 checks: counts, grain, duplicates, join multiplication, funnel reconciliation, joins, medians, 45-day rule |

## Key methodology

- **Grain:** the application. Candidate_ID is unique per row, so people cannot be told apart from applications. Requisition metrics are kept at requisition grain and never share a denominator with application metrics.
- **Joins:** `LEFT JOIN` from earlier to later stages, so drop-offs remain in the data with NULL downstream fields. Event data is aggregated to one row per application before joining, and row counts are verified at every step.
- **Stages:** Interview = `Interview_Status = 'Completed'`; Selection = `Final_Status = 'Selected'`; Offer = `Offer_Date` present; Join = `Joining_Status = 'Joined'` with a joining date. Selection and offer coincide in this data.
- **Time to fill:** requisition start to the last actual join, for Filled and Closed requisitions only. Open requisitions are reported by age at 31 Dec 2026 (the last date in the data). A requisition breaches the target only when time to fill is strictly over 45 days.
- **Segments:** a segment needs at least 30 applications (or 30 completed requisitions for time to fill); segments under 5% of volume are labelled as small share. Underperforming means conversion at least 20% below the baseline; Slow means median time to fill at least 25% above it.
- **Recruiter fairness:** each recruiter is benchmarked against other recruiters on the same department × priority × size band × requisition status (leave-own-out), using completed requisitions only.

## Known data limitations

- There are no dates for background verification, document verification or training, so their duration cannot be measured.
- There is no offer-acceptance flag or date, and no separate selection date.
- `Training_Completed = Yes` appears only for joiners, so training cannot be tested as a cause of joining.
- No persistent person ID exists. Seven phone numbers appear on two applications each.
- Requisitions have no cancellation date. 10,222 offers were made on requisitions that were later cancelled.
- 469 "Filled" requisitions are below full headcount, so "Filled" is a status label, not proof of full staffing.
- 3,595 records are dated after 4 Dec 2026. The data runs to 31 Dec 2026.
- There is no cost or channel-spend data, so cost per hire by source cannot be calculated.
- Rejection reasons are spread almost evenly across categories, which limits their explanatory value.

## Validation results (final run)

- 70 of 70 Q-statements executed without error (`query_results/_execution_log.csv`).
- All 24 validation checks in Q65–Q70 passed, including:
  - zero duplicate application IDs and zero join multiplication (200,355 rows at every step);
  - stage losses reconcile to 135,389 = applications − joins;
  - the product of stage conversions equals the 32.4254% overall rate;
  - joins equal `Actual_Hires` for all 1,800 requisitions;
  - the PERCENTILE_CONT median matches the exact median;
  - the 45-day count matches direct date arithmetic.
- The PPTX passed the OOXML validator. Every slide was rendered to an image and checked for overflow and overlap.
