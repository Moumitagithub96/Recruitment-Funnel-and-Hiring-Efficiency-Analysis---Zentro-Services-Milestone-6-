# Zentro Data Dictionary

Generated from query Q03 (types DuckDB infers from each CSV) and Q04 (NULL profile). Row counts: Fact_Requisition 1,800; Fact_Interview 200,355; Dim_Calendar 1,096. Source files are in `data/` and were not modified.

## Fact_Requisition.csv

One row per requisition. Primary key `Job_ID`.

| Column | Inferred type | NULLs | Meaning / values |
|---|---|---|---|
| Job_ID | VARCHAR | 0 | Requisition key (JOB00001...). PK in Fact_Requisition; FK in Fact_Interview |
| Company_Name | VARCHAR | 0 | Client company the requisition is raised for (20 values) |
| Position | VARCHAR | 0 | Job role (20 values) |
| Department | VARCHAR | 0 | Department (10 values) |
| Employment_Type | VARCHAR | 0 | Gig / Contract / Full Time |
| Priority | VARCHAR | 0 | Low / Medium / High / Critical |
| Hiring_Manager | VARCHAR | 0 | Client hiring manager (35 names) |
| Recruitment_Start_Date | DATE | 0 | Date the requisition opened (time-to-fill start) |
| Expected_Closing_Date | DATE | 0 | Planned closing date (plan, not outcome) |
| Location | VARCHAR | 0 | Job city (27 values) |
| State | VARCHAR | 0 | State of the job (requisition) or of the candidate (application) |
| Zone | VARCHAR | 0 | North / South / East / West |
| Open_Positions | BIGINT | 0 | Headcount requested |
| Salary_Min | BIGINT | 0 | Lower bound of requisition salary band (monthly, INR) |
| Salary_Max | BIGINT | 0 | Upper bound of requisition salary band |
| Experience_Required | VARCHAR | 0 | Experience band required |
| Education | VARCHAR | 0 | Education required (requisition) / held (candidate) |
| Shift | VARCHAR | 0 | Day / Night / Rotational |
| Work_Mode | VARCHAR | 0 | Field / Office |
| Recruiter | VARCHAR | 0 | Recruiter owning the requisition (25 names; identical on both tables) |
| Status | VARCHAR | 0 | Requisition status: Filled / Closed / Open / Cancelled |
| Remarks | VARCHAR | 1,597 | Free-text remark; mostly blank, cancellation reasons on cancelled reqs |
| Actual_Hires | BIGINT | 0 | Hires against the requisition; equals count of Joined applications |
| Closing_Date | DATE | 267 | Date the requisition closed; equals last joining date for Filled/Closed; blank for Open |

## Fact_Interview.csv

One row per application (candidate x requisition). Primary key `Candidate_ID`; foreign key `Job_ID` -> Fact_Requisition. Despite its name it holds the whole journey: application, interview, selection, offer, verification, training and joining.

| Column | Inferred type | NULLs | Meaning / values |
|---|---|---|---|
| Candidate_ID | VARCHAR | 0 | Application key; unique per row (not a person ID) |
| Job_ID | VARCHAR | 0 | Requisition key (JOB00001...). PK in Fact_Requisition; FK in Fact_Interview |
| Applicant_Name | VARCHAR | 0 | PERSONAL DATA - not used in analysis |
| Gender | VARCHAR | 0 | Male / Female |
| Age | BIGINT | 0 | Candidate age (years) |
| Phone_Number | BIGINT | 0 | PERSONAL DATA - only used to count possible repeat applicants |
| State | VARCHAR | 0 | State of the job (requisition) or of the candidate (application) |
| City | VARCHAR | 0 | Candidate home city |
| Application_Source | VARCHAR | 0 | Channel (18 values) |
| Application_Date | DATE | 0 | Date the application was received |
| Resume_Score | BIGINT | 0 | Screening score 0-100 |
| Experience_Years | DOUBLE | 0 | Candidate experience |
| Education | VARCHAR | 0 | Education required (requisition) / held (candidate) |
| Vehicle_Owned | VARCHAR | 0 | Bike / Car / blank |
| License_Status | VARCHAR | 0 | Valid / Expired / blank |
| Interview_Mode | VARCHAR | 0 | Walk-In / Face-to-Face / Phone Screening / Virtual Interview |
| Telecaller | VARCHAR | 0 | Telecaller who contacted the candidate (40 names) |
| Interview_Date | DATE | 55,358 | Interview date; blank when Not Scheduled |
| Interview_Status | VARCHAR | 0 | Completed / No Show / Not Scheduled (funnel stage 3) |
| Interview_Round | BIGINT | 55,358 | Rounds held (1-3); blank when not scheduled |
| Final_Status | VARCHAR | 0 | Selected / Rejected / Waitlisted (funnel stage 4) |
| Rejection_Reason | VARCHAR | 64,975 | Recorded reason for any non-join; blank only for joiners |
| Offer_Date | DATE | 90,300 | Offer date; present for every Selected row (funnel stage 5) |
| Joining_Date | DATE | 135,380 | Actual joining date; present only for Joined |
| Days_to_Join | BIGINT | 135,380 | Joining_Date - Offer_Date (verified exact) |
| Expected_Salary | BIGINT | 0 | Candidate's expected monthly salary |
| Offered_Salary | BIGINT | 90,300 | Offered monthly salary; blank when no offer |
| Background_Verification | VARCHAR | 90,300 | Pass / Pending / Fail; blank when no offer |
| Document_Verification | VARCHAR | 90,300 | Complete / Pending / Incomplete; blank when no offer |
| Training_Completed | BOOLEAN | 90,300 | Yes / No; Yes only for joiners |
| Joining_Status | VARCHAR | 0 | Joined / Offer Declined / No Show / On Hold / Waitlisted / Cancelled / Rejected (funnel stage 6 = Joined) |
| Recruiter | VARCHAR | 0 | Recruiter owning the requisition (25 names; identical on both tables) |

## Dim_Calendar.csv

One row per date, 2024-01-01 to 2026-12-31. Joined on Application_Date for month/quarter labels.

| Column | Inferred type | NULLs | Meaning / values |
|---|---|---|---|
| Date | DATE | 0 | Calendar date (PK) |
| Day | BIGINT | 0 | Day of month |
| Day_Name | VARCHAR | 0 | Weekday name |
| Week | BIGINT | 0 | Week number |
| Month_Number | BIGINT | 0 | 1-12 |
| Month_Name | VARCHAR | 0 | Month name |
| Quarter | BIGINT | 0 | 1-4 |
| Year | BIGINT | 0 | 2024-2026 |
| Financial_Year | VARCHAR | 0 | Indian FY (Apr-Mar) |
| Weekday_Weekend | VARCHAR | 0 | Weekday / Weekend |
| Is_Month_End | BOOLEAN | 0 | Flag |
| Is_Quarter_End | BOOLEAN | 0 | Flag |
| Is_Year_End | BOOLEAN | 0 | Flag |

## Derived analytical tables (created by the SQL file)

| Table | Grain | Built in | Purpose |
|---|---|---|---|
| req_clean | requisition (1,800) | Q11 | Typed requisitions with status flags, size band, planned days |
| app_clean | application (200,355) | Q12 | Typed applications without personal data |
| agg_interview | application (200,355) | Q13 | First interview date, rounds, attended / no-show / not-scheduled flags |
| agg_offer | offered application (110,049) | Q14 | Offer date and offered salary, one row per application |
| agg_post_offer | offered application (110,049) | Q15 | Verification, training, joining date |
| recruitment_journey | application (200,355) | Q16 | Unified journey: stage flags s2-s6, stage intervals, salary gap band |
| req_outcome | requisition (1,800) | Q20 | Requisition funnel counts, time to fill, 45-day flag, open age |
| funnel_all | stage (6) | Q24 | Consolidated funnel |
| seg_app_long / segment_perf | dimension x segment | Q34-Q35 | Segment performance with size rules and classifications |
| recruiter_adjusted | recruiter (25) | Q40 | Mix-adjusted recruiter conversion |
