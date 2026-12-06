# Zentro Data Quality Report

**Scope:** the three CSV files in `data/` (Fact_Requisition 1,800 rows, Fact_Interview 200,355 rows, Dim_Calendar 1,096 rows).
**Method:** every check below is a query in `output/01_SQL/Zentro_Recruitment_Funnel_Analysis.sql`; the query ID is given for each. Each result is also a sheet in the workbook (sheets 40-47).
**Principle:** no record was deleted or altered. Issues are flagged and their effect on the analysis is stated.

## 1. Overall verdict

The data is structurally clean. Keys are unique, every relationship resolves, all dates parse, and stage dates always run in the right order. The material issues are about meaning rather than errors: work recorded against cancelled requisitions, a "Filled" label that does not mean fully staffed, missing event dates for verification and training, and records dated after the analysis date.

## 2. Structural checks (all passed)

| Check | Query | Result |
|---|---|---|
| Rows loaded = rows in CSV | Q02, Q65 | 1,800 / 200,355 / 1,096 |
| Full-row duplicates (applications) | Q05 | 0 |
| Duplicate Candidate_ID | Q05 | 0 (Candidate_ID is unique per row) |
| Duplicate Job_ID | Q05 | 0 |
| Duplicate calendar dates | Q05 | 0 |
| Blank Candidate_ID / Job_ID | Q08 | 0 / 0 |
| Applications linked to a non-existent requisition | Q08 | 0 |
| Requisitions with no applications | Q08 | 0 |
| Application / requisition dates missing from Dim_Calendar | Q08 | 0 / 0 |
| Recruiter differs between application and requisition | Q08 | 0 |
| Values failing date or number conversion | Q10 | 0 in every column |
| Rows lost or multiplied during preparation | Q17, Q66 | 0 (200,355 rows and keys at every step) |

## 3. Sequence and logic checks

| Rule | Query | Rows affected | Effect on analysis |
|---|---|---|---|
| Interview before application | Q18 | 0 | None |
| Offer before interview | Q18 | 0 | None |
| Offer issued without "Selected" status | Q18 | 0 | None |
| "Selected" without an offer date | Q18 | 0 | Selection and offer are the same event, so the Selection -> Offer step shows 0% loss. Reported as such, not hidden. |
| Joining before offer | Q18 | 0 | None |
| Negative cycle time at any stage | Q18 | 0 | None |
| Days_to_Join differs from Joining_Date - Offer_Date | Q18 | 0 | Days_to_Join is reliable; computed intervals are used anyway |
| Multiple offers for one application | Q18, Q09 | 0 | No offer de-duplication needed |
| Records reaching a stage without the previous one | Q19 | 0 | Funnel stages are properly nested |
| Joins differ from Actual_Hires on the requisition | Q68 | 0 of 1,800 | The two sources reconcile exactly (64,966) |
| Joined candidates on cancelled requisitions | Q18 | 0 | Cancelled requisitions are never counted as filled |

## 4. Issues found and how they are handled

| # | Issue | Query | Rows | Handling and effect |
|---|---|---|---|---|
| 1 | **Offers made against requisitions later cancelled** | Q18, Q54 | 10,222 offers (18,752 applications) | Kept. They are part of the real offer-stage loss, but reported separately so the live-requisition offer-to-join rate (65.1%) is not understated. Treated as a finding (F3). |
| 2 | **Applications received after the requisition closing date** | Q18 | 10,134 | Kept. They can only drop out. They lower conversion slightly; the completed-requisition funnel (Q26) is shown alongside the headline. |
| 3 | **"Filled" requisitions below full headcount** | Q18, Q21 | 469 of 972 | "Filled" is treated as a status label, not as 100% staffed. Position fill rate is reported separately (Filled 92.8%). |
| 4 | **No offer-acceptance field** | Q06 | all offers | Acceptance cannot be measured. "Offer not explicitly declined" (89,909) is shown as a proxy and never counted as a join. |
| 5 | **No selection date** | Q06, Q07 | all selections | Interview -> selection and selection -> offer cannot be timed separately; interview -> offer is used. |
| 6 | **No dates for background verification, document verification or training** | Q04, Q07 | all offers | The duration of these steps cannot be measured. Their outcome effect is analysed instead. Listed under "questions the data cannot answer". |
| 7 | **Training_Completed = "Yes" only for joiners, "No" for everyone else with an offer** | Q18 | 64,966 / 45,083 | Training carries no independent information about joining; it is not used as an explanatory variable. |
| 8 | **Records dated after the analysis date (4 Dec 2026)** | Q18 | 3,595 | Kept. The data runs to 31 Dec 2026, so that date is used as the age reference for open requisitions. Flagged as a limitation. |
| 9 | **Open requisitions are right-censored** | Q21 | 267 reqs, 37,072 apps | Time to fill is only computed for completed (Filled/Closed) requisitions with a join. Trends use completed requisitions only. Open requisitions are reported by age. |
| 10 | **Candidate_ID is unique per application, not per person** | Q05, Q09 | n/a | The application is the analytical grain. "Unique candidates" cannot be counted; 7 phone numbers appear twice and may be repeat applicants (count only, no personal data used). |
| 11 | **Offered salary outside the requisition's salary band** | Q18 | 3,138 offers | Kept; the band is guidance. Salary analysis uses offered vs expected, not the band. |
| 12 | **Candidate city differs from job location** | Q18 | 23,360 | Not an error (candidates relocate). Conversion is identical with or without a match, so it is not analysed further. |
| 13 | **Rejection reasons are spread almost evenly across categories** | Q27, Q58 | all non-joins | Reasons are reported but given little weight; within each transition the categories are near-equal, which limits what they reveal. |
| 14 | **Personal data present (Applicant_Name, Phone_Number)** | Q12 | all | Excluded from every analytical table and from all outputs. |
| 15 | **Sparse optional columns** | Q04 | Vehicle_Owned 79,642 blank; License_Status 86,942 blank; Remarks 1,597 blank | Not used in the funnel. Blank interview, offer, verification and joining fields are expected for candidates who dropped out and are kept as NULL (not converted to outcomes). |

## 5. Bottom line for the reader

None of the issues required deleting or correcting data. Two affect how results must be read: cancelled and open requisitions pull the all-application conversion down (32.4% vs 37.7% on completed requisitions), and the absence of verification, training and acceptance dates means the offer-to-join step can be analysed by outcome but not by duration.
