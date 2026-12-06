# Methodology and Stage Definitions

## 1. Environment

- **Engine:** DuckDB (Python package `duckdb`, version 2.0.1 at run time). No database was configured in the project, so a local, file-free DuckDB session is used for reproducibility.
- **Dialect:** DuckDB SQL (PostgreSQL-compatible). Uses `PERCENTILE_CONT(...) WITHIN GROUP`, `FILTER (WHERE ...)`, `ROLLUP`, window functions and `read_csv`.
- **Loading:** each CSV is loaded with every column as text (S01-S03), so the source is preserved exactly. Typing happens in Q10-Q16 with explicit casts, and conversion failures are counted (all zero).

## 2. Analytical grain

`Fact_Interview` has one row per application. `Candidate_ID` never repeats, so it identifies an **application** (a candidate x requisition pair), not a person. All funnel measures are counted at application grain. Requisition measures (time to fill, 45-day target) are counted at requisition grain. The two are never mixed in one denominator.

Event information (interview, offer, verification, joining) sits in the same file. It is still aggregated to one row per application (Q13-Q15) before joining, so that duplicate events, if present, could not multiply rows. Row counts are checked after every step (Q17, Q66).

All joins from earlier stages to later ones are `LEFT JOIN`s, so candidates who drop out stay in the data with NULL later-stage fields. `INNER JOIN` is used only where both sides must exist by definition (for example, a requisition-level table joined to its own size-band median).

## 3. Funnel stage definitions

| # | Stage | Source column | Condition (values that exist in the data) | Stage date | Missing records | Duplicates |
|---|---|---|---|---|---|---|
| 1 | Requisition | Fact_Requisition.Job_ID | Every requisition. Status reported separately: Filled 972, Closed 417, Open 267, Cancelled 144 | Recruitment_Start_Date | None | Job_ID unique |
| 2 | Application | Fact_Interview.Candidate_ID | Every row (200,355) | Application_Date | None | Candidate_ID unique |
| 3 | Interview | Interview_Status | `= 'Completed'` (128,290). `No Show` (16,709) and `Not Scheduled` (55,356) are losses | Interview_Date (MIN per application) | Interview_Date NULL when not scheduled; kept | Aggregated with MIN/MAX |
| 4 | Selection | Final_Status | `= 'Selected'` (110,049). `Rejected` and `Waitlisted` are losses | none exists; offer date used | n/a | n/a |
| 5 | Offer | Offer_Date | `IS NOT NULL` (110,049; identical to Selected) | Offer_Date | NULL = no offer; kept | Max 1 per application (checked) |
| 6 | Joining | Joining_Status, Joining_Date | `Joining_Status = 'Joined' AND Joining_Date IS NOT NULL` (64,966) | Joining_Date | NULL = not joined; kept | n/a |

Rules applied throughout:

- A candidate who never reaches a stage keeps NULL fields for that stage and later ones. Missing events are never converted into successes.
- Accepted offers are not joins. There is no acceptance field, so "offer not explicitly declined" is shown only as a proxy.
- Cancelled requisitions are never counted as filled, and their applications stay in the all-application funnel.
- "Waitlisted" candidates are treated as not progressed as of the data cut-off.

## 4. Metric definitions

| Metric | Definition | Query |
|---|---|---|
| Stage conversion rate | Applications progressing to the next stage / applications entering the stage x 100 | Q24 |
| Drop-off rate | (Entering - progressed) / entering x 100 | Q24 |
| Drop-off volume | Entering - progressed | Q24 |
| Overall conversion | Actual joins / all applications x 100 = 32.43% | Q22 |
| Major drop-off stage | Either (1) at least 20% of all application losses, or (2) drop-off rate at least 1.5x the average stage drop-off rate. Each test is applied separately; a sensitivity run excludes the zero-loss Selection -> Offer step from the average | Q32, Q33 |
| Time to fill (requisition) | Recruitment_Start_Date to the requisition's last actual joining date, for Filled/Closed requisitions with at least one join. The last joining date equals Closing_Date for all 1,389 (Q70) | Q20 |
| Time to fill (hire) | Recruitment_Start_Date to each joiner's Joining_Date | Q48 |
| 45-day breach | Time to fill strictly greater than 45 days | Q20, Q70 |
| Open requisition age | Start date to 31 Dec 2026 (last date in the data); reported as age, not time to fill | Q20, Q51 |
| Stage cycle time | Days between consecutive stage dates for the same application, only where both dates exist | Q16, Q48 |
| Slow segment | Median time to fill at least 25% above the overall median (39 days -> 48.75 days; hire-level 31 -> 38.75 for sources) | Q35 |
| Underperforming segment | Conversion at least 20% below the overall rate in relative terms (32.43% -> 25.94%; on completed requisitions 37.67% -> 30.14%) | Q35 |
| Salary gap | (Offered_Salary - Expected_Salary) / Expected_Salary x 100, banded at -5%, 0%, +5% | Q16 |

## 5. Minimum segment size

The brief sets a minimum of "30 candidates or 5% of the relevant population". Applying 5% of 200,355 applications (10,018) as a hard floor would exclude 12 of 18 sources and most locations, which would remove most of the comparison. The rule is therefore applied as follows:

- **Inclusion:** a segment is classified only if it has at least 30 applications (conversion) or at least 30 completed requisitions (time to fill).
- **Materiality:** segments below 5% of applications are labelled "Small share (<5%)" and treated as lower-confidence, but not dropped.

Excluded or low-confidence segments are listed in Q47: no segment fails the 30-application rule. Four fall under 30 completed requisitions for time to fill (Administration department; Office Executive, Operations Executive and Telecaller roles). Their time to fill is shown and flagged as low confidence.

## 6. Fair recruiter comparison

Raw recruiter conversion mixes recruiter performance with the requisitions each recruiter was given. Two controls are used:

1. **Completed requisitions only.** This removes cancelled requisitions (0 joins by definition) and open ones (still in progress).
2. **Indirect standardisation with a leave-own-out benchmark (Q40).** Applications are grouped into cells of department x priority x size band x requisition status. For each recruiter and cell, the expected join rate is the rate achieved by *other* recruiters in the same cell. Expected joins are summed across the recruiter's cells, and observed / expected is reported. Leaving the recruiter out prevents a recruiter's own results from defining their benchmark. A finer cell (adding position and location) was tested and rejected, because many cells then contain a single requisition, and the ratio becomes 1.00 by construction.

A ratio at or below 0.80 would be "underperforming after adjustment". None is (range 0.90-1.08). Time to fill is compared with the median for the same size band (Q42).

## 7. Median calculation

All medians use `PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY x)`, which interpolates between the two middle values for even counts and ignores NULLs. Q69 recomputes the requisition and hire-level time-to-fill medians with an exact `ROW_NUMBER()` method; both agree.

## 8. Deep-dive design

- **Deep dive 1 (offer -> joining):** offer outcome, then salary gap band, then verification status within each salary band, then the verification combinations that block joins and the cleared candidates who were still lost. Levels 2-4 use completed requisitions so open pipelines and cancellations do not distort rates.
- **Deep dive 2 (45-day misses):** breach rate, then requisition size band, then priority and department within requisitions of 50 or fewer positions, then a stage decomposition of the *last* hire's journey for late vs on-time requisitions.

## 9. Validation

Q65-Q70 return `expected` and `actual` for 24 checks: source counts, grain, duplicate IDs, join multiplication, funnel and stage-conversion reconciliation, joins vs Actual_Hires, cancelled-requisition joins, median method and the 45-day rule. `run_analysis.py` fails if any row differs. All passed on the final run.

## 10. Charts and presentation

Every chart in the deck is a native PowerPoint chart built by `build_deck.js` directly from the query result CSVs, and every slide cites its source queries. Most figures in the slide text are also read from the CSVs at build time. A small number of supporting figures (for example the 994 / 253 / 161 ageing counts and the 10,353 pending-verification offers) were typed from query output and re-checked against Q51 and Q57.
