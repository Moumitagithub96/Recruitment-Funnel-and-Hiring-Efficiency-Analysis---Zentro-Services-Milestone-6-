/* =====================================================================================
   Recruitment Funnel and Hiring Efficiency Analysis | Zentro Services | Milestone 6
   -------------------------------------------------------------------------------------
   Engine / dialect : DuckDB 1.x / 2.x (PostgreSQL-compatible SQL dialect)
   Run from         : the "Projects/Milestone 6" folder (CSV paths below are relative to it)
   How to run       : duckdb zentro.duckdb < output/01_SQL/Zentro_Recruitment_Funnel_Analysis.sql
                      or  python output/03_Supporting_Analysis/run_analysis.py
   Source files     : data/Fact_Requisition.csv  (1 row = 1 requisition, key Job_ID)
                      data/Fact_Interview.csv    (1 row = 1 application, key Candidate_ID)
                      data/Dim_Calendar.csv      (1 row = 1 calendar date)
   Analytical grain : application (Candidate_ID x Job_ID). Candidate_ID is unique per row,
                      so it identifies an application, not a person.
   Median method    : PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ...), cross-checked
                      against an exact ROW_NUMBER() median in the validation section.
   Conventions      : S-numbered statements load raw data; Q-numbered statements are the
                      analysis, in execution order. Raw tables are never altered.
                      Personal data (Applicant_Name, Phone_Number) is excluded from every
                      analytical table; Phone_Number is only used in a duplicate count.
   ===================================================================================== */


/* =====================================================================================
   SETUP - LOAD RAW DATA (all columns as text so the source is preserved exactly)
   ===================================================================================== */

-- S01: Load the requisition file as untyped text.
CREATE OR REPLACE TABLE raw_requisition AS
SELECT Job_ID, Company_Name, Position, Department, Employment_Type, Priority, Hiring_Manager,
       Recruitment_Start_Date, Expected_Closing_Date, Location, State, Zone, Open_Positions,
       Salary_Min, Salary_Max, Experience_Required, Education, Shift, Work_Mode, Recruiter,
       Status, Remarks, Actual_Hires, Closing_Date
FROM read_csv('data/Fact_Requisition.csv', header = true, all_varchar = true);

-- S02: Load the application/interview file as untyped text.
CREATE OR REPLACE TABLE raw_application AS
SELECT Candidate_ID, Job_ID, Applicant_Name, Gender, Age, Phone_Number, State, City,
       Application_Source, Application_Date, Resume_Score, Experience_Years, Education,
       Vehicle_Owned, License_Status, Interview_Mode, Telecaller, Interview_Date,
       Interview_Status, Interview_Round, Final_Status, Rejection_Reason, Offer_Date,
       Joining_Date, Days_to_Join, Expected_Salary, Offered_Salary, Background_Verification,
       Document_Verification, Training_Completed, Joining_Status, Recruiter
FROM read_csv('data/Fact_Interview.csv', header = true, all_varchar = true);

-- S03: Load the calendar dimension as untyped text.
CREATE OR REPLACE TABLE raw_calendar AS
SELECT "Date", "Day", Day_Name, Week, Month_Number, Month_Name, Quarter, "Year",
       Financial_Year, Weekday_Weekend, Is_Month_End, Is_Quarter_End, Is_Year_End
FROM read_csv('data/Dim_Calendar.csv', header = true, all_varchar = true);


/* =====================================================================================
   SECTION A - DATA EXPLORATION
   ===================================================================================== */

-- Q01: List the tables available in the database with their column counts.
SELECT t.table_name, COUNT(c.column_name) AS column_count
FROM information_schema.tables AS t
JOIN information_schema.columns AS c
  ON c.table_name = t.table_name AND c.table_schema = t.table_schema
WHERE t.table_schema = 'main' AND t.table_name LIKE 'raw_%'
GROUP BY t.table_name
ORDER BY t.table_name;

-- Q02: Count the records in every source table.
SELECT 'raw_requisition' AS table_name, COUNT(*) AS record_count FROM raw_requisition
UNION ALL SELECT 'raw_application', COUNT(*) FROM raw_application
UNION ALL SELECT 'raw_calendar', COUNT(*) FROM raw_calendar
ORDER BY table_name;

-- Q03: Inspect the inferred schema of each source file (types DuckDB detects from the CSV).
SELECT 'Fact_Requisition' AS source_file, column_name, column_type
FROM (DESCRIBE SELECT * FROM read_csv_auto('data/Fact_Requisition.csv'))  -- SELECT * is used only to describe the file
UNION ALL
SELECT 'Fact_Interview', column_name, column_type
FROM (DESCRIBE SELECT * FROM read_csv_auto('data/Fact_Interview.csv'))
UNION ALL
SELECT 'Dim_Calendar', column_name, column_type
FROM (DESCRIBE SELECT * FROM read_csv_auto('data/Dim_Calendar.csv'));

-- Q04: Profile NULL values per column in the two fact tables.
SELECT 'raw_requisition' AS table_name, column_name, count AS row_count,
       CAST(null_percentage AS DOUBLE) AS null_pct,
       ROUND(count * CAST(null_percentage AS DOUBLE) / 100) AS null_count, approx_unique
FROM (SUMMARIZE raw_requisition)
UNION ALL
SELECT 'raw_application', column_name, count, CAST(null_percentage AS DOUBLE),
       ROUND(count * CAST(null_percentage AS DOUBLE) / 100), approx_unique
FROM (SUMMARIZE raw_application)
ORDER BY table_name, null_count DESC, column_name;

-- Q05: Identify duplicate records and duplicate keys.
SELECT 'Full-row duplicates in raw_application' AS check_name,
       COUNT(*) - (SELECT COUNT(*) FROM (SELECT DISTINCT Candidate_ID, Job_ID, Applicant_Name, Phone_Number, Application_Date, Application_Source FROM raw_application)) AS issue_count
FROM raw_application
UNION ALL
SELECT 'Duplicate Candidate_ID (application key)', COUNT(*) - COUNT(DISTINCT Candidate_ID) FROM raw_application
UNION ALL
SELECT 'Duplicate Job_ID (requisition key)', COUNT(*) - COUNT(DISTINCT Job_ID) FROM raw_requisition
UNION ALL
SELECT 'Duplicate calendar dates', COUNT(*) - COUNT(DISTINCT "Date") FROM raw_calendar
UNION ALL
SELECT 'Phone numbers shared by more than one application', COUNT(*)
FROM (SELECT Phone_Number FROM raw_application GROUP BY Phone_Number HAVING COUNT(*) > 1)
UNION ALL
SELECT 'Same phone applying twice to the same requisition', COUNT(*)
FROM (SELECT Phone_Number, Job_ID FROM raw_application GROUP BY Phone_Number, Job_ID HAVING COUNT(*) > 1);

-- Q06: Inspect every recruitment status field and its values.
SELECT 'Requisition Status' AS field, Status AS value, COUNT(*) AS records FROM raw_requisition GROUP BY Status
UNION ALL SELECT 'Interview_Status', Interview_Status, COUNT(*) FROM raw_application GROUP BY Interview_Status
UNION ALL SELECT 'Final_Status', Final_Status, COUNT(*) FROM raw_application GROUP BY Final_Status
UNION ALL SELECT 'Joining_Status', Joining_Status, COUNT(*) FROM raw_application GROUP BY Joining_Status
UNION ALL SELECT 'Background_Verification', COALESCE(Background_Verification, '(blank)'), COUNT(*) FROM raw_application GROUP BY Background_Verification
UNION ALL SELECT 'Document_Verification', COALESCE(Document_Verification, '(blank)'), COUNT(*) FROM raw_application GROUP BY Document_Verification
UNION ALL SELECT 'Training_Completed', COALESCE(Training_Completed, '(blank)'), COUNT(*) FROM raw_application GROUP BY Training_Completed
ORDER BY field, records DESC;

-- Q07: Inspect the date range and fill rate of every date column.
SELECT 'Recruitment_Start_Date' AS date_column, MIN(Recruitment_Start_Date) AS min_date, MAX(Recruitment_Start_Date) AS max_date, COUNT(Recruitment_Start_Date) AS populated FROM raw_requisition
UNION ALL SELECT 'Expected_Closing_Date', MIN(Expected_Closing_Date), MAX(Expected_Closing_Date), COUNT(Expected_Closing_Date) FROM raw_requisition
UNION ALL SELECT 'Closing_Date', MIN(Closing_Date), MAX(Closing_Date), COUNT(Closing_Date) FROM raw_requisition
UNION ALL SELECT 'Application_Date', MIN(Application_Date), MAX(Application_Date), COUNT(Application_Date) FROM raw_application
UNION ALL SELECT 'Interview_Date', MIN(Interview_Date), MAX(Interview_Date), COUNT(Interview_Date) FROM raw_application
UNION ALL SELECT 'Offer_Date', MIN(Offer_Date), MAX(Offer_Date), COUNT(Offer_Date) FROM raw_application
UNION ALL SELECT 'Joining_Date', MIN(Joining_Date), MAX(Joining_Date), COUNT(Joining_Date) FROM raw_application
UNION ALL SELECT 'Calendar Date', MIN("Date"), MAX("Date"), COUNT("Date") FROM raw_calendar;

-- Q08: Validate primary-key uniqueness and foreign-key coverage between the tables.
SELECT 'Applications whose Job_ID is missing from requisitions' AS check_name, COUNT(*) AS issue_count
FROM raw_application AS a LEFT JOIN raw_requisition AS r ON r.Job_ID = a.Job_ID WHERE r.Job_ID IS NULL
UNION ALL
SELECT 'Requisitions with no applications', COUNT(*)
FROM raw_requisition AS r LEFT JOIN raw_application AS a ON a.Job_ID = r.Job_ID WHERE a.Job_ID IS NULL
UNION ALL
SELECT 'Applications with blank Candidate_ID', COUNT(*) FROM raw_application WHERE Candidate_ID IS NULL
UNION ALL
SELECT 'Applications with blank Job_ID', COUNT(*) FROM raw_application WHERE Job_ID IS NULL
UNION ALL
SELECT 'Application dates not found in Dim_Calendar', COUNT(*)
FROM raw_application AS a LEFT JOIN raw_calendar AS c ON c."Date" = a.Application_Date WHERE c."Date" IS NULL
UNION ALL
SELECT 'Requisition start dates not found in Dim_Calendar', COUNT(*)
FROM raw_requisition AS r LEFT JOIN raw_calendar AS c ON c."Date" = r.Recruitment_Start_Date WHERE c."Date" IS NULL
UNION ALL
SELECT 'Recruiter on application differs from recruiter on requisition', COUNT(*)
FROM raw_application AS a JOIN raw_requisition AS r ON r.Job_ID = a.Job_ID WHERE a.Recruiter <> r.Recruiter;

-- Q09: Validate join cardinality (applications per requisition, rows per application).
SELECT 'Applications per requisition' AS relationship,
       MIN(n) AS min_rows, MEDIAN(n) AS median_rows, MAX(n) AS max_rows, COUNT(*) AS parent_keys
FROM (SELECT Job_ID, COUNT(*) AS n FROM raw_application GROUP BY Job_ID)
UNION ALL
SELECT 'Rows per Candidate_ID', MIN(n), MEDIAN(n), MAX(n), COUNT(*)
FROM (SELECT Candidate_ID, COUNT(*) AS n FROM raw_application GROUP BY Candidate_ID)
UNION ALL
SELECT 'Offer records per Candidate_ID', MIN(n), MEDIAN(n), MAX(n), COUNT(*)
FROM (SELECT Candidate_ID, COUNT(*) AS n FROM raw_application WHERE Offer_Date IS NOT NULL GROUP BY Candidate_ID)
UNION ALL
SELECT 'Requisition rows per Job_ID', MIN(n), MEDIAN(n), MAX(n), COUNT(*)
FROM (SELECT Job_ID, COUNT(*) AS n FROM raw_requisition GROUP BY Job_ID);


/* =====================================================================================
   SECTION B - DATA PREPARATION
   ===================================================================================== */

-- Q10: Standardise dates and numbers - count values that fail to convert to the target type.
SELECT 'Recruitment_Start_Date' AS column_name, COUNT(*) FILTER (WHERE Recruitment_Start_Date IS NOT NULL AND TRY_CAST(Recruitment_Start_Date AS DATE) IS NULL) AS failed_casts FROM raw_requisition
UNION ALL SELECT 'Expected_Closing_Date', COUNT(*) FILTER (WHERE Expected_Closing_Date IS NOT NULL AND TRY_CAST(Expected_Closing_Date AS DATE) IS NULL) FROM raw_requisition
UNION ALL SELECT 'Closing_Date', COUNT(*) FILTER (WHERE Closing_Date IS NOT NULL AND TRY_CAST(Closing_Date AS DATE) IS NULL) FROM raw_requisition
UNION ALL SELECT 'Open_Positions / Actual_Hires', COUNT(*) FILTER (WHERE TRY_CAST(Open_Positions AS INTEGER) IS NULL OR TRY_CAST(Actual_Hires AS INTEGER) IS NULL) FROM raw_requisition
UNION ALL SELECT 'Application_Date', COUNT(*) FILTER (WHERE Application_Date IS NOT NULL AND TRY_CAST(Application_Date AS DATE) IS NULL) FROM raw_application
UNION ALL SELECT 'Interview_Date', COUNT(*) FILTER (WHERE Interview_Date IS NOT NULL AND TRY_CAST(Interview_Date AS DATE) IS NULL) FROM raw_application
UNION ALL SELECT 'Offer_Date', COUNT(*) FILTER (WHERE Offer_Date IS NOT NULL AND TRY_CAST(Offer_Date AS DATE) IS NULL) FROM raw_application
UNION ALL SELECT 'Joining_Date', COUNT(*) FILTER (WHERE Joining_Date IS NOT NULL AND TRY_CAST(Joining_Date AS DATE) IS NULL) FROM raw_application
UNION ALL SELECT 'Expected_Salary / Offered_Salary', COUNT(*) FILTER (WHERE TRY_CAST(Expected_Salary AS DOUBLE) IS NULL OR (Offered_Salary IS NOT NULL AND TRY_CAST(Offered_Salary AS DOUBLE) IS NULL)) FROM raw_application;

-- Q11: Prepare the clean requisition-level dataset (typed, with status flags and size bands).
CREATE OR REPLACE TABLE req_clean AS
SELECT
    r.Job_ID                                         AS job_id,
    r.Company_Name                                   AS client_company,
    r.Position                                       AS job_role,
    r.Department                                     AS department,
    r.Employment_Type                                AS employment_type,
    r.Priority                                       AS priority,
    r.Location                                       AS location,
    r.State                                          AS state,
    r.Zone                                           AS zone,
    r.Recruiter                                      AS recruiter,
    r.Status                                         AS req_status,
    r.Remarks                                        AS remarks,
    CAST(r.Open_Positions AS INTEGER)                AS open_positions,
    CAST(r.Actual_Hires AS INTEGER)                  AS actual_hires,
    CAST(r.Salary_Min AS INTEGER)                    AS salary_min,
    CAST(r.Salary_Max AS INTEGER)                    AS salary_max,
    CAST(r.Recruitment_Start_Date AS DATE)           AS req_start_date,
    CAST(r.Expected_Closing_Date AS DATE)            AS expected_close_date,
    TRY_CAST(r.Closing_Date AS DATE)                 AS closing_date,
    DATE_DIFF('day', CAST(r.Recruitment_Start_Date AS DATE), CAST(r.Expected_Closing_Date AS DATE)) AS planned_days,
    CASE WHEN r.Status IN ('Filled', 'Closed') THEN 1 ELSE 0 END AS is_completed,
    CASE WHEN r.Status = 'Cancelled' THEN 1 ELSE 0 END           AS is_cancelled,
    CASE WHEN r.Status = 'Open' THEN 1 ELSE 0 END                AS is_open,
    CASE WHEN CAST(r.Open_Positions AS INTEGER) <= 20  THEN '1. 1-20 positions'
         WHEN CAST(r.Open_Positions AS INTEGER) <= 50  THEN '2. 21-50 positions'
         WHEN CAST(r.Open_Positions AS INTEGER) <= 200 THEN '3. 51-200 positions'
         ELSE '4. 200+ positions' END                AS size_band,
    STRFTIME(CAST(r.Recruitment_Start_Date AS DATE), '%Y-Q') || QUARTER(CAST(r.Recruitment_Start_Date AS DATE)) AS start_quarter
FROM raw_requisition AS r;

-- Q12: Prepare the application-level dataset (one row per Candidate_ID; personal data excluded).
CREATE OR REPLACE TABLE app_clean AS
SELECT
    a.Candidate_ID                         AS application_id,
    a.Job_ID                               AS job_id,
    a.Gender                               AS gender,
    CAST(a.Age AS INTEGER)                 AS age,
    a.State                                AS candidate_state,
    a.City                                 AS candidate_city,
    a.Application_Source                   AS application_source,
    CAST(a.Application_Date AS DATE)       AS application_date,
    CAST(a.Resume_Score AS INTEGER)        AS resume_score,
    CAST(a.Experience_Years AS DOUBLE)     AS experience_years,
    a.Education                            AS candidate_education,
    a.Interview_Mode                       AS interview_mode,
    a.Telecaller                           AS telecaller,
    a.Interview_Status                     AS interview_status,
    a.Final_Status                         AS final_status,
    a.Rejection_Reason                     AS rejection_reason,
    a.Joining_Status                       AS joining_status,
    CAST(a.Expected_Salary AS DOUBLE)      AS expected_salary
FROM raw_application AS a;

-- Q13: Aggregate interview events to application grain (guards against multiple interview rows).
CREATE OR REPLACE TABLE agg_interview AS
SELECT
    a.Candidate_ID                                                      AS application_id,
    COUNT(a.Interview_Date)                                             AS interview_records,
    MIN(TRY_CAST(a.Interview_Date AS DATE))                             AS first_interview_date,
    MAX(CAST(TRY_CAST(a.Interview_Round AS DOUBLE) AS INTEGER))         AS interview_rounds,
    MAX(CASE WHEN a.Interview_Status = 'Completed' THEN 1 ELSE 0 END)   AS interview_completed,
    MAX(CASE WHEN a.Interview_Status = 'No Show' THEN 1 ELSE 0 END)     AS interview_no_show,
    MAX(CASE WHEN a.Interview_Status = 'Not Scheduled' THEN 1 ELSE 0 END) AS interview_not_scheduled
FROM raw_application AS a
GROUP BY a.Candidate_ID;

-- Q14: Aggregate offer events to application grain (one offer per application expected).
CREATE OR REPLACE TABLE agg_offer AS
SELECT
    a.Candidate_ID                               AS application_id,
    COUNT(*)                                     AS offer_records,
    MIN(CAST(a.Offer_Date AS DATE))              AS offer_date,
    MAX(CAST(a.Offered_Salary AS DOUBLE))        AS offered_salary
FROM raw_application AS a
WHERE a.Offer_Date IS NOT NULL
GROUP BY a.Candidate_ID;

-- Q15: Aggregate verification, training and joining events to application grain (post-offer only).
CREATE OR REPLACE TABLE agg_post_offer AS
SELECT
    a.Candidate_ID                                                        AS application_id,
    MAX(a.Background_Verification)                                        AS background_verification,
    MAX(a.Document_Verification)                                          AS document_verification,
    MAX(a.Training_Completed)                                             AS training_completed,
    MAX(CASE WHEN a.Background_Verification = 'Pass'
              AND a.Document_Verification = 'Complete' THEN 1 ELSE 0 END) AS verification_cleared,
    MIN(TRY_CAST(a.Joining_Date AS DATE))                                 AS joining_date,
    MAX(CAST(TRY_CAST(a.Days_to_Join AS DOUBLE) AS INTEGER))              AS days_to_join_source
FROM raw_application AS a
WHERE a.Offer_Date IS NOT NULL
GROUP BY a.Candidate_ID;

-- Q16: Build the unified recruitment journey (LEFT JOINs keep every application, incl. drop-offs).
CREATE OR REPLACE TABLE recruitment_journey AS
SELECT
    a.application_id, a.job_id, a.application_source, a.application_date, a.interview_mode,
    a.interview_status, a.final_status, a.rejection_reason, a.joining_status,
    a.expected_salary, a.candidate_city, a.gender, a.resume_score,
    r.client_company, r.job_role, r.department, r.employment_type, r.priority, r.location, r.zone,
    r.recruiter, r.req_status, r.size_band, r.open_positions, r.req_start_date, r.closing_date,
    r.is_completed AS req_is_completed,
    i.interview_rounds, i.first_interview_date, i.interview_no_show, i.interview_not_scheduled,
    o.offer_date, o.offered_salary,
    p.background_verification, p.document_verification, p.training_completed,
    p.verification_cleared, p.joining_date, p.days_to_join_source,
    -- stage flags (each stage is a subset of the previous one; validated in Q19)
    1                                                                         AS s2_applied,
    COALESCE(i.interview_completed, 0)                                        AS s3_interviewed,
    CASE WHEN a.final_status = 'Selected' THEN 1 ELSE 0 END                   AS s4_selected,
    CASE WHEN o.offer_date IS NOT NULL THEN 1 ELSE 0 END                      AS s5_offered,
    CASE WHEN a.joining_status = 'Joined' AND p.joining_date IS NOT NULL THEN 1 ELSE 0 END AS s6_joined,
    -- stage intervals (NULL when the later event never happened)
    DATE_DIFF('day', r.req_start_date, a.application_date)                    AS days_req_to_application,
    DATE_DIFF('day', a.application_date, i.first_interview_date)              AS days_app_to_interview,
    DATE_DIFF('day', i.first_interview_date, o.offer_date)                    AS days_interview_to_offer,
    DATE_DIFF('day', o.offer_date, p.joining_date)                            AS days_offer_to_join,
    DATE_DIFF('day', r.req_start_date, p.joining_date)                        AS days_req_to_join,
    -- salary alignment
    ROUND((o.offered_salary - a.expected_salary) / a.expected_salary * 100, 2) AS salary_gap_pct,
    CASE WHEN o.offered_salary IS NULL THEN NULL
         WHEN (o.offered_salary - a.expected_salary) / a.expected_salary * 100 < -5 THEN '1. More than 5% below expectation'
         WHEN (o.offered_salary - a.expected_salary) / a.expected_salary * 100 < 0  THEN '2. 0-5% below expectation'
         WHEN (o.offered_salary - a.expected_salary) / a.expected_salary * 100 < 5  THEN '3. 0-5% above expectation'
         ELSE '4. 5% or more above expectation' END                           AS salary_gap_band,
    c.Year || '-' || LPAD(c.Month_Number, 2, '0')                             AS application_month,
    c.Year || '-Q' || c.Quarter                                               AS application_quarter
FROM app_clean AS a
LEFT JOIN agg_interview  AS i ON i.application_id = a.application_id
LEFT JOIN agg_offer      AS o ON o.application_id = a.application_id
LEFT JOIN agg_post_offer AS p ON p.application_id = a.application_id
LEFT JOIN req_clean      AS r ON r.job_id = a.job_id
LEFT JOIN raw_calendar   AS c ON CAST(c."Date" AS DATE) = a.application_date;

-- Q17: Reconcile row counts before and after every preparation step (no loss, no multiplication).
SELECT 'raw_application' AS step, COUNT(*) AS row_count, COUNT(DISTINCT Candidate_ID) AS distinct_keys FROM raw_application
UNION ALL SELECT 'app_clean', COUNT(*), COUNT(DISTINCT application_id) FROM app_clean
UNION ALL SELECT 'agg_interview', COUNT(*), COUNT(DISTINCT application_id) FROM agg_interview
UNION ALL SELECT 'agg_offer', COUNT(*), COUNT(DISTINCT application_id) FROM agg_offer
UNION ALL SELECT 'agg_post_offer', COUNT(*), COUNT(DISTINCT application_id) FROM agg_post_offer
UNION ALL SELECT 'recruitment_journey', COUNT(*), COUNT(DISTINCT application_id) FROM recruitment_journey
UNION ALL SELECT 'raw_requisition', COUNT(*), COUNT(DISTINCT Job_ID) FROM raw_requisition
UNION ALL SELECT 'req_clean', COUNT(*), COUNT(DISTINCT job_id) FROM req_clean;

-- Q18: Run data-quality rule checks on dates, sequences and status logic (issues are flagged, not deleted).
SELECT 'Interview before application' AS rule_name, COUNT(*) FILTER (WHERE first_interview_date < application_date) AS affected_rows FROM recruitment_journey
UNION ALL SELECT 'Offer before interview', COUNT(*) FILTER (WHERE offer_date < first_interview_date) FROM recruitment_journey
UNION ALL SELECT 'Offer issued without Selected status', COUNT(*) FILTER (WHERE s5_offered = 1 AND s4_selected = 0) FROM recruitment_journey
UNION ALL SELECT 'Selected without an offer date', COUNT(*) FILTER (WHERE s4_selected = 1 AND s5_offered = 0) FROM recruitment_journey
UNION ALL SELECT 'Joining before offer', COUNT(*) FILTER (WHERE joining_date < offer_date) FROM recruitment_journey
UNION ALL SELECT 'Negative cycle time (any stage)', COUNT(*) FILTER (WHERE days_app_to_interview < 0 OR days_interview_to_offer < 0 OR days_offer_to_join < 0 OR days_req_to_application < 0) FROM recruitment_journey
UNION ALL SELECT 'Days_to_Join differs from Joining_Date - Offer_Date', COUNT(*) FILTER (WHERE days_to_join_source <> days_offer_to_join) FROM recruitment_journey
UNION ALL SELECT 'Multiple offers for one application', COUNT(*) FILTER (WHERE offer_records > 1) FROM agg_offer
UNION ALL SELECT 'Application received after requisition closing date', COUNT(*) FILTER (WHERE application_date > closing_date) FROM recruitment_journey
UNION ALL SELECT 'Offers made against cancelled requisitions', COUNT(*) FILTER (WHERE req_status = 'Cancelled' AND s5_offered = 1) FROM recruitment_journey
UNION ALL SELECT 'Joined candidates on cancelled requisitions', COUNT(*) FILTER (WHERE req_status = 'Cancelled' AND s6_joined = 1) FROM recruitment_journey
UNION ALL SELECT 'Requisitions marked Filled but hires below open positions', COUNT(*) FILTER (WHERE req_status = 'Filled' AND actual_hires < open_positions) FROM req_clean
UNION ALL SELECT 'Requisitions with hires above open positions', COUNT(*) FILTER (WHERE actual_hires > open_positions) FROM req_clean
UNION ALL SELECT 'Open requisitions with a closing date', COUNT(*) FILTER (WHERE req_status = 'Open' AND closing_date IS NOT NULL) FROM req_clean
UNION ALL SELECT 'Offered salary outside requisition salary band', COUNT(*) FILTER (WHERE r.offered_salary < q.salary_min OR r.offered_salary > q.salary_max) FROM recruitment_journey AS r JOIN req_clean AS q ON q.job_id = r.job_id
UNION ALL SELECT 'Joined but Training_Completed not Yes', COUNT(*) FILTER (WHERE s6_joined = 1 AND training_completed <> 'Yes') FROM recruitment_journey
UNION ALL SELECT 'Training_Completed = Yes but not joined', COUNT(*) FILTER (WHERE s6_joined = 0 AND training_completed = 'Yes') FROM recruitment_journey
UNION ALL SELECT 'Rejection reason present on a joined record', COUNT(*) FILTER (WHERE s6_joined = 1 AND rejection_reason IS NOT NULL) FROM recruitment_journey
UNION ALL SELECT 'Candidate city differs from job location', COUNT(*) FILTER (WHERE candidate_city <> location) FROM recruitment_journey
UNION ALL SELECT 'Dates later than the analysis date (2026-12-04)', COUNT(*) FILTER (WHERE application_date > DATE '2026-12-04' OR joining_date > DATE '2026-12-04') FROM recruitment_journey;

-- Q19: Confirm stage flags are nested (no record reaches a stage without the previous one).
SELECT
    COUNT(*) FILTER (WHERE s3_interviewed > s2_applied)  AS interview_without_application,
    COUNT(*) FILTER (WHERE s4_selected > s3_interviewed) AS selected_without_interview,
    COUNT(*) FILTER (WHERE s5_offered > s4_selected)     AS offered_without_selection,
    COUNT(*) FILTER (WHERE s6_joined > s5_offered)       AS joined_without_offer
FROM recruitment_journey;


/* =====================================================================================
   SECTION C - FUNNEL BASELINE
   ===================================================================================== */

-- Q20: Build the requisition outcome table (requisition grain; time to fill = start to last actual join).
CREATE OR REPLACE TABLE req_outcome AS
WITH req_apps AS (
    SELECT j.job_id,
           COUNT(*)                  AS applications,
           SUM(j.s3_interviewed)     AS interviews,
           SUM(j.s4_selected)        AS selections,
           SUM(j.s5_offered)         AS offers,
           SUM(j.s6_joined)          AS joins,
           MIN(j.application_date)   AS first_application_date,
           MIN(CASE WHEN j.s6_joined = 1 THEN j.joining_date END) AS first_join_date,
           MAX(CASE WHEN j.s6_joined = 1 THEN j.joining_date END) AS last_join_date
    FROM recruitment_journey AS j
    GROUP BY j.job_id
)
SELECT r.job_id, r.client_company, r.job_role, r.department, r.employment_type, r.priority, r.location,
       r.zone, r.recruiter, r.req_status, r.remarks, r.open_positions, r.actual_hires, r.size_band,
       r.req_start_date, r.expected_close_date, r.closing_date, r.planned_days, r.start_quarter,
       r.is_completed, r.is_cancelled, r.is_open,
       COALESCE(ra.applications, 0) AS applications,
       COALESCE(ra.interviews, 0)   AS interviews,
       COALESCE(ra.selections, 0)   AS selections,
       COALESCE(ra.offers, 0)       AS offers,
       COALESCE(ra.joins, 0)        AS joins,
       ra.first_application_date, ra.first_join_date, ra.last_join_date,
       ROUND(100.0 * r.actual_hires / NULLIF(r.open_positions, 0), 1) AS fill_rate_pct,
       -- completed time to fill: only for Filled/Closed requisitions that produced at least one join
       CASE WHEN r.is_completed = 1 AND ra.joins > 0
            THEN DATE_DIFF('day', r.req_start_date, ra.last_join_date) END     AS time_to_fill_days,
       CASE WHEN r.is_completed = 1 AND ra.joins > 0
            THEN DATE_DIFF('day', r.req_start_date, ra.first_join_date) END    AS time_to_first_join_days,
       CASE WHEN r.is_completed = 1 AND ra.joins > 0
            THEN CASE WHEN DATE_DIFF('day', r.req_start_date, ra.last_join_date) > 45 THEN 1 ELSE 0 END END AS exceeds_45_days,
       -- open requisitions: observed age at the data cut-off, not a completed time to fill
       CASE WHEN r.is_open = 1 THEN DATE_DIFF('day', r.req_start_date, DATE '2026-12-31') END AS open_age_days
FROM req_clean AS r
LEFT JOIN req_apps AS ra ON ra.job_id = r.job_id;

-- Q21: Distinguish open, filled, closed and cancelled requisitions with their outcomes.
SELECT req_status,
       COUNT(*)                                             AS requisitions,
       SUM(open_positions)                                  AS open_positions,
       SUM(actual_hires)                                    AS actual_hires,
       ROUND(100.0 * SUM(actual_hires) / SUM(open_positions), 1) AS position_fill_pct,
       SUM(applications)                                    AS applications,
       SUM(offers)                                          AS offers,
       SUM(joins)                                           AS joins,
       ROUND(100.0 * SUM(joins) / SUM(applications), 1)     AS app_to_join_pct,
       COUNT(*) FILTER (WHERE actual_hires = open_positions) AS fully_staffed_reqs
FROM req_outcome
GROUP BY req_status
ORDER BY CASE req_status WHEN 'Filled' THEN 1 WHEN 'Closed' THEN 2 WHEN 'Open' THEN 3 ELSE 4 END;

-- Q22: Calculate the headline baseline KPIs (one row per metric).
SELECT metric, value FROM (
    SELECT 1 AS ord, 'Total requisitions' AS metric, CAST(COUNT(*) AS DOUBLE) AS value FROM req_outcome
    UNION ALL SELECT 2, 'Completed requisitions (Filled + Closed)', SUM(is_completed) FROM req_outcome
    UNION ALL SELECT 3, 'Open requisitions', SUM(is_open) FROM req_outcome
    UNION ALL SELECT 4, 'Cancelled requisitions', SUM(is_cancelled) FROM req_outcome
    UNION ALL SELECT 5, 'Total open positions', SUM(open_positions) FROM req_outcome
    UNION ALL SELECT 6, 'Total applications', COUNT(*) FROM recruitment_journey
    UNION ALL SELECT 7, 'Distinct application IDs (candidates not separately identifiable)', COUNT(DISTINCT application_id) FROM recruitment_journey
    UNION ALL SELECT 8, 'Interviews completed', SUM(s3_interviewed) FROM recruitment_journey
    UNION ALL SELECT 9, 'Selections', SUM(s4_selected) FROM recruitment_journey
    UNION ALL SELECT 10, 'Offers issued', SUM(s5_offered) FROM recruitment_journey
    UNION ALL SELECT 11, 'Offers not explicitly declined (acceptance proxy)', COUNT(*) FILTER (WHERE s5_offered = 1 AND joining_status <> 'Offer Declined') FROM recruitment_journey
    UNION ALL SELECT 12, 'Actual joins', SUM(s6_joined) FROM recruitment_journey
    UNION ALL SELECT 13, 'Overall application-to-join conversion %', ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2) FROM recruitment_journey
    UNION ALL SELECT 14, 'Overall drop-off %', ROUND(100.0 - 100.0 * SUM(s6_joined) / COUNT(*), 2) FROM recruitment_journey
    UNION ALL SELECT 15, 'Position fill rate % (hires / open positions, all reqs)', ROUND(100.0 * SUM(actual_hires) / SUM(open_positions), 2) FROM req_outcome
    UNION ALL SELECT 16, 'Median time to fill, days (completed reqs, start to last join)', PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) FROM req_outcome
    UNION ALL SELECT 17, 'Median time to first join, days (completed reqs)', PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_first_join_days) FROM req_outcome
    UNION ALL SELECT 18, 'Median hire-level time to fill, days (start to each join)', PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_req_to_join) FROM recruitment_journey
    UNION ALL SELECT 19, 'Completed requisitions exceeding 45 days', SUM(exceeds_45_days) FROM req_outcome
    UNION ALL SELECT 20, 'Completed requisitions exceeding 45 days %', ROUND(100.0 * AVG(exceeds_45_days), 2) FROM req_outcome
    UNION ALL SELECT 21, 'Hires joining more than 45 days after requisition start %', ROUND(100.0 * AVG(CASE WHEN days_req_to_join > 45 THEN 1.0 ELSE 0 END) FILTER (WHERE s6_joined = 1), 2) FROM recruitment_journey
    UNION ALL SELECT 22, 'Open requisitions already older than 45 days (at 2026-12-31)', COUNT(*) FILTER (WHERE open_age_days > 45) FROM req_outcome
) AS kpi
ORDER BY ord;


/* =====================================================================================
   SECTION D - END-TO-END FUNNEL
   ===================================================================================== */

-- Q23: Requisition-grain funnel (how many requisitions reach each stage at least once).
WITH stages AS (
    SELECT 1 AS stage_no, 'Requisition raised' AS stage, COUNT(*) AS reqs FROM req_outcome
    UNION ALL SELECT 2, 'Received >=1 application', COUNT(*) FILTER (WHERE applications > 0) FROM req_outcome
    UNION ALL SELECT 3, 'Completed >=1 interview', COUNT(*) FILTER (WHERE interviews > 0) FROM req_outcome
    UNION ALL SELECT 4, 'Selected >=1 candidate', COUNT(*) FILTER (WHERE selections > 0) FROM req_outcome
    UNION ALL SELECT 5, 'Issued >=1 offer', COUNT(*) FILTER (WHERE offers > 0) FROM req_outcome
    UNION ALL SELECT 6, 'Achieved >=1 actual join', COUNT(*) FILTER (WHERE joins > 0) FROM req_outcome
)
SELECT stage_no, stage, reqs AS requisitions,
       ROUND(100.0 * reqs / FIRST_VALUE(reqs) OVER (ORDER BY stage_no), 1) AS pct_of_raised
FROM stages ORDER BY stage_no;

-- Q24: Consolidated six-stage funnel (stage 1 at requisition grain; stages 2-6 on all 200,355 applications).
CREATE OR REPLACE TABLE funnel_all AS
WITH c AS (
    SELECT (SELECT COUNT(*) FROM req_outcome)                       AS n_req,
           (SELECT COUNT(*) FILTER (WHERE applications > 0) FROM req_outcome) AS n_req_with_apps,
           SUM(s2_applied) AS n_app, SUM(s3_interviewed) AS n_int, SUM(s4_selected) AS n_sel,
           SUM(s5_offered) AS n_off, SUM(s6_joined) AS n_join
    FROM recruitment_journey
), s AS (
    SELECT 1 AS stage_no, 'Requisition'  AS stage, 'requisition' AS grain, n_req AS entering, n_req_with_apps AS progressed FROM c
    UNION ALL SELECT 2, 'Application', 'application', n_app, n_int  FROM c
    UNION ALL SELECT 3, 'Interview',   'application', n_int, n_sel  FROM c
    UNION ALL SELECT 4, 'Selection',   'application', n_sel, n_off  FROM c
    UNION ALL SELECT 5, 'Offer',       'application', n_off, n_join FROM c
    UNION ALL SELECT 6, 'Joining',     'application', n_join, NULL  FROM c
)
SELECT stage_no, stage, grain, entering, progressed,
       ROUND(100.0 * progressed / entering, 2)              AS conversion_pct,
       ROUND(100.0 * (entering - progressed) / entering, 2) AS dropoff_pct,
       entering - progressed                                AS dropoff_volume
FROM s;

-- Q25: Display the consolidated funnel with each stage's share of all application losses.
SELECT stage_no, stage, grain, entering, progressed, conversion_pct, dropoff_pct, dropoff_volume,
       CASE WHEN grain = 'application' AND dropoff_volume IS NOT NULL
            THEN ROUND(100.0 * dropoff_volume / SUM(CASE WHEN grain = 'application' THEN dropoff_volume END) OVER (), 2) END AS share_of_total_losses_pct
FROM funnel_all ORDER BY stage_no;

-- Q26: Same funnel restricted to completed requisitions (removes open-pipeline and cancellation effects).
SELECT 'Application' AS stage, COUNT(*) AS entering, SUM(s3_interviewed) AS progressed,
       ROUND(100.0 * SUM(s3_interviewed) / COUNT(*), 2) AS conversion_pct, COUNT(*) - SUM(s3_interviewed) AS dropoff_volume
FROM recruitment_journey WHERE req_is_completed = 1
UNION ALL SELECT 'Interview', SUM(s3_interviewed), SUM(s4_selected), ROUND(100.0 * SUM(s4_selected) / SUM(s3_interviewed), 2), SUM(s3_interviewed) - SUM(s4_selected) FROM recruitment_journey WHERE req_is_completed = 1
UNION ALL SELECT 'Selection', SUM(s4_selected), SUM(s5_offered), ROUND(100.0 * SUM(s5_offered) / SUM(s4_selected), 2), SUM(s4_selected) - SUM(s5_offered) FROM recruitment_journey WHERE req_is_completed = 1
UNION ALL SELECT 'Offer', SUM(s5_offered), SUM(s6_joined), ROUND(100.0 * SUM(s6_joined) / SUM(s5_offered), 2), SUM(s5_offered) - SUM(s6_joined) FROM recruitment_journey WHERE req_is_completed = 1
UNION ALL SELECT 'Overall (application to join)', COUNT(*), SUM(s6_joined), ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2), COUNT(*) - SUM(s6_joined) FROM recruitment_journey WHERE req_is_completed = 1;

-- Q27: Break down where candidates leave at each losing transition, with the recorded status and reason.
SELECT 'Application -> Interview' AS transition, interview_status AS outcome, COALESCE(rejection_reason, '(none)') AS recorded_reason,
       COUNT(*) AS applications, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_transition_losses
FROM recruitment_journey WHERE s3_interviewed = 0 GROUP BY interview_status, rejection_reason
UNION ALL
SELECT 'Interview -> Selection', final_status, COALESCE(rejection_reason, '(none)'), COUNT(*), ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)
FROM recruitment_journey WHERE s3_interviewed = 1 AND s4_selected = 0 GROUP BY final_status, rejection_reason
UNION ALL
SELECT 'Offer -> Joining', joining_status || CASE WHEN req_status = 'Cancelled' THEN ' (cancelled requisition)' ELSE '' END,
       '(see Q57-Q58)', COUNT(*), ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)
FROM recruitment_journey WHERE s5_offered = 1 AND s6_joined = 0
GROUP BY joining_status || CASE WHEN req_status = 'Cancelled' THEN ' (cancelled requisition)' ELSE '' END
ORDER BY transition, applications DESC;

-- Q28: Reconcile the funnel - stage losses add up to total losses and conversions multiply to the overall rate.
SELECT
    (SELECT SUM(dropoff_volume) FROM funnel_all WHERE grain = 'application')                       AS sum_stage_dropoffs,
    (SELECT COUNT(*) - SUM(s6_joined) FROM recruitment_journey)                                     AS total_application_losses,
    (SELECT ROUND(EXP(SUM(LN(progressed * 1.0 / entering))) * 100, 4) FROM funnel_all WHERE grain = 'application' AND progressed IS NOT NULL) AS product_of_stage_conversions_pct,
    (SELECT ROUND(100.0 * SUM(s6_joined) / COUNT(*), 4) FROM recruitment_journey)                   AS overall_conversion_pct;


/* =====================================================================================
   SECTION E - FUNNEL OVER TIME
   ===================================================================================== */

-- Q29: Monthly funnel by application month (all applications; recent months are still in progress).
SELECT application_month,
       COUNT(*)              AS applications,
       SUM(s3_interviewed)   AS interviews,
       SUM(s4_selected)      AS selections,
       SUM(s5_offered)       AS offers,
       SUM(s6_joined)        AS joins,
       ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2)                        AS overall_conversion_pct,
       ROUND(100.0 - 100.0 * SUM(s3_interviewed) / COUNT(*), 2)           AS app_to_interview_dropoff_pct,
       ROUND(100.0 - 100.0 * SUM(s4_selected) / NULLIF(SUM(s3_interviewed), 0), 2) AS interview_to_selection_dropoff_pct,
       ROUND(100.0 - 100.0 * SUM(s6_joined) / NULLIF(SUM(s5_offered), 0), 2)       AS offer_to_join_dropoff_pct,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_req_to_join)       AS median_hire_ttf_days,
       ROUND(100.0 * SUM(CASE WHEN req_status = 'Open' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_apps_on_open_reqs,
       ROUND(100.0 * SUM(CASE WHEN req_status = 'Cancelled' THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_apps_on_cancelled_reqs
FROM recruitment_journey
GROUP BY application_month
ORDER BY application_month;

-- Q30: Quarterly funnel for completed requisitions by requisition start quarter (like-for-like trend).
SELECT r.start_quarter,
       COUNT(DISTINCT r.job_id)                              AS completed_reqs,
       SUM(r.applications)                                   AS applications,
       SUM(r.interviews)                                     AS interviews,
       SUM(r.selections)                                     AS selections,
       SUM(r.offers)                                         AS offers,
       SUM(r.joins)                                          AS joins,
       ROUND(100.0 * SUM(r.joins) / SUM(r.applications), 2)  AS overall_conversion_pct,
       ROUND(100.0 * SUM(r.joins) / SUM(r.offers), 2)        AS offer_to_join_pct,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.time_to_fill_days) AS median_time_to_fill_days,
       ROUND(100.0 * AVG(r.exceeds_45_days), 1)              AS pct_reqs_over_45_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.open_positions)    AS median_open_positions
FROM req_outcome AS r
WHERE r.is_completed = 1
GROUP BY r.start_quarter
ORDER BY r.start_quarter;

-- Q31: Year-on-year trend for completed requisitions (is efficiency improving or deteriorating?).
SELECT YEAR(r.req_start_date)                                AS start_year,
       COUNT(*)                                              AS completed_reqs,
       SUM(r.applications)                                   AS applications,
       SUM(r.joins)                                          AS joins,
       ROUND(100.0 * SUM(r.interviews) / SUM(r.applications), 2) AS app_to_interview_pct,
       ROUND(100.0 * SUM(r.selections) / SUM(r.interviews), 2)   AS interview_to_selection_pct,
       ROUND(100.0 * SUM(r.joins) / SUM(r.offers), 2)            AS offer_to_join_pct,
       ROUND(100.0 * SUM(r.joins) / SUM(r.applications), 2)      AS overall_conversion_pct,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.time_to_fill_days) AS median_time_to_fill_days,
       ROUND(100.0 * AVG(r.exceeds_45_days), 1)              AS pct_reqs_over_45_days
FROM req_outcome AS r
WHERE r.is_completed = 1
GROUP BY YEAR(r.req_start_date)
ORDER BY start_year;


/* =====================================================================================
   SECTION F - MAJOR DROP-OFF IDENTIFICATION
   ===================================================================================== */

-- Q32: Classify major drop-off stages using both mandatory tests (>=20% of losses; >=1.5x average rate).
WITH t AS (
    SELECT stage_no, stage || ' -> next stage' AS transition, entering, dropoff_volume, dropoff_pct
    FROM funnel_all WHERE grain = 'application' AND progressed IS NOT NULL
), m AS (
    SELECT AVG(dropoff_pct) AS avg_dropoff_pct, SUM(dropoff_volume) AS total_losses FROM t
)
SELECT t.stage_no, t.transition, t.entering, t.dropoff_volume, t.dropoff_pct,
       ROUND(m.avg_dropoff_pct, 2)                                   AS avg_stage_dropoff_pct,
       ROUND(t.dropoff_pct / m.avg_dropoff_pct, 2)                   AS relative_dropoff_rate,
       ROUND(100.0 * t.dropoff_volume / m.total_losses, 2)           AS share_of_total_losses_pct,
       CASE WHEN 100.0 * t.dropoff_volume / m.total_losses >= 20 THEN 'Yes' ELSE 'No' END AS test1_share_ge_20pct,
       CASE WHEN t.dropoff_pct >= 1.5 * m.avg_dropoff_pct THEN 'Yes' ELSE 'No' END       AS test2_rate_ge_1_5x_avg,
       CASE WHEN 100.0 * t.dropoff_volume / m.total_losses >= 20 OR t.dropoff_pct >= 1.5 * m.avg_dropoff_pct
            THEN 'MAJOR' ELSE 'Not major' END                        AS classification
FROM t CROSS JOIN m
ORDER BY t.stage_no;

-- Q33: Sensitivity check - repeat test 2 excluding the zero-loss Selection->Offer step from the average.
WITH t AS (
    SELECT stage, dropoff_pct, dropoff_volume FROM funnel_all
    WHERE grain = 'application' AND progressed IS NOT NULL AND dropoff_volume > 0
)
SELECT t.stage, t.dropoff_pct, ROUND(AVG(t.dropoff_pct) OVER (), 2) AS avg_excl_zero_step,
       CASE WHEN t.dropoff_pct >= 1.5 * AVG(t.dropoff_pct) OVER () THEN 'Yes' ELSE 'No' END AS test2_rate_ge_1_5x_avg
FROM t;


/* =====================================================================================
   SECTION G - SEGMENT ANALYSIS
   Conversion segments use applications (minimum 30). Time-to-fill segments use completed
   requisitions (minimum 30). "Material" = at least 5% of the relevant population.
   Underperforming = conversion at least 20% below overall (relative).
   Slow = median time to fill at least 25% above the overall median.
   ===================================================================================== */

-- Q34: Unpivot each application into its five segment dimensions (one row per application per dimension).
CREATE OR REPLACE TABLE seg_app_long AS
SELECT 'Application Source' AS dimension, application_source AS segment, application_id, s3_interviewed, s4_selected, s5_offered, s6_joined, days_req_to_join, req_is_completed, CASE WHEN req_status = 'Cancelled' THEN 1 ELSE 0 END AS on_cancelled_req FROM recruitment_journey
UNION ALL SELECT 'Recruiter',  recruiter,  application_id, s3_interviewed, s4_selected, s5_offered, s6_joined, days_req_to_join, req_is_completed, CASE WHEN req_status = 'Cancelled' THEN 1 ELSE 0 END AS on_cancelled_req FROM recruitment_journey
UNION ALL SELECT 'Department', department, application_id, s3_interviewed, s4_selected, s5_offered, s6_joined, days_req_to_join, req_is_completed, CASE WHEN req_status = 'Cancelled' THEN 1 ELSE 0 END AS on_cancelled_req FROM recruitment_journey
UNION ALL SELECT 'Location',   location,   application_id, s3_interviewed, s4_selected, s5_offered, s6_joined, days_req_to_join, req_is_completed, CASE WHEN req_status = 'Cancelled' THEN 1 ELSE 0 END AS on_cancelled_req FROM recruitment_journey
UNION ALL SELECT 'Job Role',   job_role,   application_id, s3_interviewed, s4_selected, s5_offered, s6_joined, days_req_to_join, req_is_completed, CASE WHEN req_status = 'Cancelled' THEN 1 ELSE 0 END AS on_cancelled_req FROM recruitment_journey;

-- Q35: Build the segment performance table with size rules and performance classifications.
CREATE OR REPLACE TABLE segment_perf AS
WITH base AS (
    SELECT (SELECT 100.0 * SUM(s6_joined) / COUNT(*) FROM recruitment_journey) AS overall_conv,
           (SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) FROM req_outcome) AS overall_req_ttf,
           (SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_req_to_join) FROM recruitment_journey) AS overall_hire_ttf,
           (SELECT 100.0 * SUM(s6_joined) / COUNT(*) FROM recruitment_journey WHERE req_is_completed = 1) AS overall_completed_conv,
           (SELECT COUNT(*) FROM recruitment_journey) AS n_apps,
           (SELECT COUNT(*) FROM req_outcome WHERE time_to_fill_days IS NOT NULL) AS n_completed_reqs
), app_seg AS (
    SELECT dimension, segment,
           COUNT(*) AS applications, SUM(s3_interviewed) AS interviews, SUM(s4_selected) AS selections,
           SUM(s5_offered) AS offers, SUM(s6_joined) AS joins,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_req_to_join) AS median_hire_ttf_days,
           SUM(req_is_completed) AS completed_req_applications,
           SUM(s6_joined * req_is_completed) AS completed_req_joins,
           ROUND(100.0 * AVG(on_cancelled_req), 1) AS pct_apps_on_cancelled_reqs
    FROM seg_app_long GROUP BY dimension, segment
), req_long AS (
    SELECT 'Recruiter' AS dimension, recruiter AS segment, time_to_fill_days, exceeds_45_days FROM req_outcome
    UNION ALL SELECT 'Department', department, time_to_fill_days, exceeds_45_days FROM req_outcome
    UNION ALL SELECT 'Location',   location,   time_to_fill_days, exceeds_45_days FROM req_outcome
    UNION ALL SELECT 'Job Role',   job_role,   time_to_fill_days, exceeds_45_days FROM req_outcome
), req_seg AS (
    SELECT dimension, segment, COUNT(time_to_fill_days) AS completed_reqs_with_join,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) AS median_req_ttf_days,
           ROUND(100.0 * AVG(exceeds_45_days), 1) AS pct_reqs_over_45_days
    FROM req_long GROUP BY dimension, segment
)
SELECT s.dimension, s.segment, s.applications, s.interviews, s.selections, s.offers, s.joins,
       ROUND(100.0 * s.joins / s.applications, 2)                        AS conversion_pct,
       s.applications - s.joins                                          AS dropoff_volume,
       ROUND(100.0 * s.completed_req_joins / NULLIF(s.completed_req_applications, 0), 2) AS conversion_completed_reqs_pct,
       ROUND(100.0 * s.applications / b.n_apps, 2)                       AS share_of_applications_pct,
       s.pct_apps_on_cancelled_reqs,
       s.median_hire_ttf_days,
       rs.completed_reqs_with_join, rs.median_req_ttf_days, rs.pct_reqs_over_45_days,
       CASE WHEN s.applications >= 30 THEN 'Included' ELSE 'Excluded (<30 applications)' END AS conversion_sample_rule,
       CASE WHEN s.applications >= 0.05 * b.n_apps THEN 'Material (>=5% share)' ELSE 'Small share (<5%)' END AS materiality,
       CASE WHEN rs.completed_reqs_with_join IS NULL THEN 'n/a (applicant attribute)'
            WHEN rs.completed_reqs_with_join >= 30 THEN 'Included'
            ELSE 'Low confidence (<30 completed reqs)' END                AS ttf_sample_rule,
       CASE WHEN s.applications < 30 THEN 'Not classified'
            WHEN 100.0 * s.joins / s.applications <= 0.8 * b.overall_conv THEN 'Underperforming'
            WHEN 100.0 * s.joins / s.applications >= 1.2 * b.overall_conv THEN 'Above baseline'
            ELSE 'In line' END                                           AS conversion_class,
       CASE WHEN s.completed_req_applications < 30 THEN 'Not classified'
            WHEN 100.0 * s.completed_req_joins / s.completed_req_applications <= 0.8 * b.overall_completed_conv THEN 'Underperforming'
            WHEN 100.0 * s.completed_req_joins / s.completed_req_applications >= 1.2 * b.overall_completed_conv THEN 'Above baseline'
            ELSE 'In line' END                                           AS completed_reqs_class,
       CASE WHEN rs.median_req_ttf_days IS NOT NULL
            THEN CASE WHEN rs.median_req_ttf_days >= 1.25 * b.overall_req_ttf THEN 'Slow' ELSE 'Not slow' END
            ELSE CASE WHEN s.median_hire_ttf_days >= 1.25 * b.overall_hire_ttf THEN 'Slow' ELSE 'Not slow' END
       END                                                               AS speed_class,
       ROUND(b.overall_conv, 2) AS overall_conversion_pct, ROUND(b.overall_completed_conv, 2) AS overall_completed_conversion_pct, b.overall_req_ttf AS overall_median_req_ttf, b.overall_hire_ttf AS overall_median_hire_ttf
FROM app_seg AS s
CROSS JOIN base AS b
LEFT JOIN req_seg AS rs ON rs.dimension = s.dimension AND rs.segment = s.segment;

-- Q36: Application source performance, comparing each source's share of applications with its share of joins.
SELECT segment AS application_source, applications, interviews, selections, offers, joins, conversion_pct,
       conversion_completed_reqs_pct, dropoff_volume, median_hire_ttf_days, share_of_applications_pct,
       ROUND(100.0 * joins / SUM(joins) OVER (), 2)                               AS share_of_joins_pct,
       ROUND((100.0 * joins / SUM(joins) OVER ()) / share_of_applications_pct, 3) AS join_share_index,
       conversion_sample_rule, materiality, conversion_class, completed_reqs_class, speed_class
FROM segment_perf WHERE dimension = 'Application Source'
ORDER BY conversion_pct DESC;

-- Q37: Source conversion on completed requisitions only (checks the source ranking is not a mix effect).
SELECT application_source, COUNT(*) AS applications, SUM(s6_joined) AS joins,
       ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2) AS conversion_pct,
       ROUND(100.0 * SUM(s3_interviewed) / COUNT(*), 2) AS app_to_interview_pct,
       ROUND(100.0 * SUM(s6_joined) / NULLIF(SUM(s5_offered), 0), 2) AS offer_to_join_pct
FROM recruitment_journey WHERE req_is_completed = 1
GROUP BY application_source ORDER BY conversion_pct DESC;

-- Q38: Recruiter performance - raw (unadjusted) view.
SELECT segment AS recruiter, applications, interviews, selections, offers, joins, conversion_pct, conversion_completed_reqs_pct, dropoff_volume,
       median_hire_ttf_days, completed_reqs_with_join, median_req_ttf_days, pct_reqs_over_45_days,
       conversion_sample_rule, ttf_sample_rule, conversion_class, completed_reqs_class, speed_class
FROM segment_perf WHERE dimension = 'Recruiter'
ORDER BY conversion_pct;

-- Q39: Recruiter requisition mix (cancelled, open and very large requisitions differ by recruiter).
SELECT recruiter,
       COUNT(*) AS requisitions,
       SUM(is_cancelled) AS cancelled_reqs,
       SUM(is_open) AS open_reqs,
       COUNT(*) FILTER (WHERE size_band = '4. 200+ positions') AS reqs_200_plus_positions,
       SUM(applications) AS applications,
       ROUND(100.0 * SUM(CASE WHEN is_cancelled = 1 THEN applications ELSE 0 END) / SUM(applications), 1) AS pct_apps_on_cancelled_reqs,
       ROUND(100.0 * SUM(CASE WHEN is_open = 1 THEN applications ELSE 0 END) / SUM(applications), 1)      AS pct_apps_on_open_reqs
FROM req_outcome GROUP BY recruiter ORDER BY pct_apps_on_cancelled_reqs DESC;

-- Q40: Recruiter conversion adjusted for department, priority, requisition size and status (leave-own-out benchmark).
CREATE OR REPLACE TABLE recruiter_adjusted AS
WITH base AS (
    SELECT recruiter, department, priority, size_band, req_status, s6_joined
    FROM recruitment_journey WHERE req_is_completed = 1
), cell_rec AS (
    SELECT department, priority, size_band, req_status, recruiter, COUNT(*) AS n, SUM(s6_joined) AS j
    FROM base GROUP BY department, priority, size_band, req_status, recruiter
), cell_all AS (
    SELECT department, priority, size_band, req_status, SUM(n) AS n, SUM(j) AS j
    FROM cell_rec GROUP BY department, priority, size_band, req_status
), bench AS (
    SELECT cr.recruiter, cr.n, cr.j,
           (ca.j - cr.j) * 1.0 / NULLIF(ca.n - cr.n, 0) AS peer_rate   -- same cell, other recruiters only
    FROM cell_rec AS cr
    JOIN cell_all AS ca
      ON ca.department = cr.department AND ca.priority = cr.priority
     AND ca.size_band = cr.size_band AND ca.req_status = cr.req_status
)
SELECT recruiter,
       SUM(n)                                                AS completed_req_applications,
       SUM(n) FILTER (WHERE peer_rate IS NOT NULL)           AS applications_with_peer_benchmark,
       ROUND(100.0 * SUM(j) FILTER (WHERE peer_rate IS NOT NULL) / SUM(n) FILTER (WHERE peer_rate IS NOT NULL), 2) AS observed_conversion_pct,
       ROUND(100.0 * SUM(n * peer_rate) / SUM(n) FILTER (WHERE peer_rate IS NOT NULL), 2)                           AS expected_conversion_pct,
       ROUND((SUM(j) FILTER (WHERE peer_rate IS NOT NULL) * 1.0 / SUM(n) FILTER (WHERE peer_rate IS NOT NULL))
             / (SUM(n * peer_rate) / SUM(n) FILTER (WHERE peer_rate IS NOT NULL)), 3)                               AS observed_to_expected_ratio
FROM bench
GROUP BY recruiter;

-- Q41: Rank recruiters before and after adjustment and classify against the 20% rule.
SELECT a.recruiter,
       sp.conversion_pct                                AS raw_conversion_all_reqs_pct,
       a.observed_conversion_pct                        AS conversion_completed_reqs_pct,
       a.expected_conversion_pct                        AS expected_given_mix_pct,
       a.observed_to_expected_ratio,
       RANK() OVER (ORDER BY sp.conversion_pct DESC)    AS raw_rank,
       RANK() OVER (ORDER BY a.observed_to_expected_ratio DESC) AS adjusted_rank,
       a.applications_with_peer_benchmark,
       CASE WHEN a.observed_to_expected_ratio <= 0.8 THEN 'Underperforming after adjustment'
            WHEN a.observed_to_expected_ratio >= 1.2 THEN 'Outperforming after adjustment'
            WHEN a.observed_to_expected_ratio < 0.95 THEN 'Watch (5-20% below expected)'
            ELSE 'In line with expected' END            AS adjusted_class,
       sp.conversion_class                              AS raw_class
FROM recruiter_adjusted AS a
JOIN segment_perf AS sp ON sp.dimension = 'Recruiter' AND sp.segment = a.recruiter
ORDER BY a.observed_to_expected_ratio;

-- Q42: Recruiter time to fill adjusted for requisition size (median gap to the size-band median).
WITH band AS (
    SELECT size_band, PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) AS band_median
    FROM req_outcome WHERE time_to_fill_days IS NOT NULL GROUP BY size_band
)
SELECT r.recruiter, COUNT(*) AS completed_reqs,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.time_to_fill_days)                  AS median_ttf_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.time_to_fill_days - b.band_median)  AS median_days_vs_size_band,
       ROUND(100.0 * AVG(r.exceeds_45_days), 1)                                          AS pct_over_45_days
FROM req_outcome AS r JOIN band AS b ON b.size_band = r.size_band
WHERE r.time_to_fill_days IS NOT NULL
GROUP BY r.recruiter ORDER BY median_days_vs_size_band DESC;

-- Q43: Department performance.
SELECT segment AS department, applications, interviews, selections, offers, joins, conversion_pct, conversion_completed_reqs_pct, pct_apps_on_cancelled_reqs, share_of_applications_pct, dropoff_volume,
       median_hire_ttf_days, completed_reqs_with_join, median_req_ttf_days, pct_reqs_over_45_days,
       conversion_sample_rule, materiality, ttf_sample_rule, conversion_class, completed_reqs_class, speed_class
FROM segment_perf WHERE dimension = 'Department' ORDER BY conversion_pct;

-- Q44: Department conversion on completed requisitions only, with requisition size context.
SELECT department, COUNT(DISTINCT job_id) AS completed_reqs, COUNT(*) AS applications, SUM(s6_joined) AS joins,
       ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2) AS conversion_pct,
       ROUND(100.0 * SUM(s6_joined) / SUM(s5_offered), 2) AS offer_to_join_pct,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY open_positions) AS median_positions_per_application
FROM recruitment_journey WHERE req_is_completed = 1
GROUP BY department ORDER BY conversion_pct;

-- Q45: Location performance.
SELECT segment AS location, applications, interviews, selections, offers, joins, conversion_pct, conversion_completed_reqs_pct, pct_apps_on_cancelled_reqs, dropoff_volume,
       median_hire_ttf_days, completed_reqs_with_join, median_req_ttf_days, pct_reqs_over_45_days,
       conversion_sample_rule, materiality, ttf_sample_rule, conversion_class, completed_reqs_class, speed_class
FROM segment_perf WHERE dimension = 'Location' ORDER BY conversion_pct;

-- Q46: Job role performance.
SELECT segment AS job_role, applications, interviews, selections, offers, joins, conversion_pct, conversion_completed_reqs_pct, dropoff_volume,
       median_hire_ttf_days, completed_reqs_with_join, median_req_ttf_days, pct_reqs_over_45_days,
       conversion_sample_rule, materiality, ttf_sample_rule, conversion_class, completed_reqs_class, speed_class
FROM segment_perf WHERE dimension = 'Job Role' ORDER BY conversion_pct;

-- Q47: List segments excluded or flagged as low confidence by the minimum-size rules.
SELECT dimension, segment, applications, completed_reqs_with_join, conversion_sample_rule, ttf_sample_rule, materiality
FROM segment_perf
WHERE conversion_sample_rule <> 'Included' OR ttf_sample_rule LIKE 'Low confidence%'
ORDER BY dimension, segment;


/* =====================================================================================
   SECTION H - SPEED AND TIME ANALYSIS
   ===================================================================================== */

-- Q48: Median duration of every stage interval that the data supports (PERCENTILE_CONT).
SELECT interval_name, population, COUNT(days) AS records,
       PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY days) AS p25_days,
       PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY days) AS median_days,
       PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY days) AS p75_days,
       MAX(days) AS max_days
FROM (
    SELECT 1 AS ord, 'Requisition start -> application' AS interval_name, 'all applications' AS population, days_req_to_application AS days FROM recruitment_journey
    UNION ALL SELECT 2, 'Application -> interview (scheduling delay)', 'interviews completed', days_app_to_interview FROM recruitment_journey WHERE s3_interviewed = 1
    UNION ALL SELECT 3, 'Interview -> selection/offer', 'offers issued', days_interview_to_offer FROM recruitment_journey WHERE s5_offered = 1
    UNION ALL SELECT 4, 'Offer -> joining', 'actual joins', days_offer_to_join FROM recruitment_journey WHERE s6_joined = 1
    UNION ALL SELECT 5, 'Requisition start -> joining (hire-level time to fill)', 'actual joins', days_req_to_join FROM recruitment_journey WHERE s6_joined = 1
    UNION ALL SELECT 6, 'Requisition start -> last join (requisition time to fill)', 'completed reqs with joins', time_to_fill_days FROM req_outcome WHERE time_to_fill_days IS NOT NULL
    UNION ALL SELECT 7, 'Requisition start -> first join', 'completed reqs with joins', time_to_first_join_days FROM req_outcome WHERE time_to_first_join_days IS NOT NULL
) AS d
GROUP BY ord, interval_name, population
ORDER BY ord;

-- Q49: Stage durations for joined candidates only, so every interval belongs to the same completed journeys.
SELECT COUNT(*) AS joined_journeys,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_req_to_application) AS median_req_to_application,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_app_to_interview)   AS median_app_to_interview,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_interview_to_offer) AS median_interview_to_offer,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_offer_to_join)      AS median_offer_to_join,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_req_to_join)        AS median_req_to_join,
       ROUND(AVG(days_req_to_application), 1) AS mean_req_to_application,
       ROUND(AVG(days_app_to_interview), 1)   AS mean_app_to_interview,
       ROUND(AVG(days_interview_to_offer), 1) AS mean_interview_to_offer,
       ROUND(AVG(days_offer_to_join), 1)      AS mean_offer_to_join
FROM recruitment_journey WHERE s6_joined = 1;

-- Q50: Interview-to-offer and application-to-interview time by number of interview rounds.
SELECT interview_rounds, COUNT(*) AS interviewed,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_app_to_interview) AS median_app_to_interview,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_interview_to_offer) AS median_interview_to_offer,
       ROUND(100.0 * SUM(s4_selected) / COUNT(*), 2) AS selection_rate_pct
FROM recruitment_journey WHERE s3_interviewed = 1
GROUP BY interview_rounds ORDER BY interview_rounds;

-- Q51: Requisition ageing against the 45-day target (completed reqs by time to fill; open reqs by current age).
SELECT CASE WHEN is_open = 1 THEN 'Open (age at 2026-12-31)' ELSE 'Completed (time to fill)' END AS population,
       CASE WHEN COALESCE(time_to_fill_days, open_age_days) <= 30 THEN '1. 0-30 days'
            WHEN COALESCE(time_to_fill_days, open_age_days) <= 45 THEN '2. 31-45 days'
            WHEN COALESCE(time_to_fill_days, open_age_days) <= 60 THEN '3. 46-60 days'
            WHEN COALESCE(time_to_fill_days, open_age_days) <= 90 THEN '4. 61-90 days'
            ELSE '5. Over 90 days' END AS age_bucket,
       COUNT(*) AS requisitions
FROM req_outcome
WHERE time_to_fill_days IS NOT NULL OR is_open = 1
GROUP BY 1, 2 ORDER BY 1, 2;

-- Q52: 45-day breach rate by requisition size and priority (completed requisitions).
SELECT size_band, priority, COUNT(*) AS completed_reqs,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) AS median_ttf_days,
       SUM(exceeds_45_days) AS reqs_over_45,
       ROUND(100.0 * AVG(exceeds_45_days), 1) AS pct_over_45
FROM req_outcome WHERE time_to_fill_days IS NOT NULL
GROUP BY ROLLUP (size_band, priority)
ORDER BY size_band NULLS LAST, priority NULLS FIRST;

-- Q53: Planned duration (Expected_Closing_Date) versus actual time to fill by requisition size.
SELECT size_band, COUNT(*) AS completed_reqs,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY planned_days)          AS median_planned_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days)     AS median_actual_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days - planned_days) AS median_overrun_days,
       ROUND(100.0 * AVG(CASE WHEN time_to_fill_days > planned_days THEN 1.0 ELSE 0 END), 1) AS pct_missing_own_plan,
       ROUND(CORR(open_positions, time_to_fill_days), 3)                  AS corr_positions_vs_ttf
FROM req_outcome WHERE time_to_fill_days IS NOT NULL
GROUP BY ROLLUP (size_band) ORDER BY size_band NULLS LAST;


/* =====================================================================================
   SECTION I - DEEP DIVE INVESTIGATIONS
   Deep Dive 1: Offer -> Salary gap -> Verification -> Joining  (why 41% of offers do not convert)
   Deep Dive 2: 45-day misses -> Requisition size -> Priority -> Stage decomposition
   ===================================================================================== */

-- Q54: DD1 Level 1 - Offer outcomes on live requisitions (cancelled requisitions separated out).
SELECT CASE WHEN req_status = 'Cancelled' THEN 'Cancelled requisition' ELSE 'Live requisition (Filled/Closed/Open)' END AS req_group,
       COUNT(*) AS offers, SUM(s6_joined) AS joins,
       ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2) AS offer_to_join_pct,
       COUNT(*) - SUM(s6_joined) AS lost_offers,
       COUNT(*) FILTER (WHERE joining_status = 'Offer Declined') AS explicitly_declined,
       COUNT(*) FILTER (WHERE joining_status = 'No Show')        AS no_show_after_offer,
       COUNT(*) FILTER (WHERE joining_status = 'On Hold')        AS on_hold,
       COUNT(*) FILTER (WHERE joining_status = 'Waitlisted')     AS waitlisted,
       COUNT(*) FILTER (WHERE joining_status = 'Cancelled')      AS offer_cancelled,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_offer_to_join) AS median_offer_to_join_days
FROM recruitment_journey WHERE s5_offered = 1
GROUP BY 1 ORDER BY 1 DESC;

-- Q55: DD1 Level 2 - Joining rate by salary gap (offered vs expected) on completed requisitions.
SELECT salary_gap_band, COUNT(*) AS offers, SUM(s6_joined) AS joins,
       ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2) AS offer_to_join_pct,
       COUNT(*) - SUM(s6_joined) AS lost_offers,
       ROUND(100.0 * COUNT(*) FILTER (WHERE joining_status = 'Offer Declined') / COUNT(*), 2) AS declined_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE rejection_reason = 'Salary Issue') / COUNT(*), 2) AS salary_issue_reason_pct,
       ROUND(100.0 * AVG(verification_cleared), 2) AS verification_cleared_pct,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY salary_gap_pct) AS median_gap_pct,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_offer_to_join) AS median_offer_to_join_days
FROM recruitment_journey WHERE s5_offered = 1 AND req_is_completed = 1
GROUP BY salary_gap_band ORDER BY salary_gap_band;

-- Q56: DD1 Level 3 - Verification status within each salary band (separates the two effects).
SELECT CASE WHEN verification_cleared = 1 THEN 'BGV Pass + Documents Complete' ELSE 'Not cleared (Fail / Pending / Incomplete)' END AS verification_group,
       salary_gap_band, COUNT(*) AS offers, SUM(s6_joined) AS joins,
       ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2) AS offer_to_join_pct,
       COUNT(*) - SUM(s6_joined) AS lost_offers
FROM recruitment_journey WHERE s5_offered = 1 AND req_is_completed = 1
GROUP BY ROLLUP (1, salary_gap_band) ORDER BY 1 NULLS LAST, 2 NULLS FIRST;

-- Q57: DD1 Level 4 - Which verification outcome blocks joins, and how much of offer loss sits there.
SELECT background_verification, document_verification, COUNT(*) AS offers, SUM(s6_joined) AS joins,
       ROUND(100.0 * SUM(s6_joined) / COUNT(*), 2) AS offer_to_join_pct,
       COUNT(*) - SUM(s6_joined) AS lost_offers,
       ROUND(100.0 * (COUNT(*) - SUM(s6_joined)) / SUM(COUNT(*) - SUM(s6_joined)) OVER (), 2) AS share_of_offer_losses_pct,
       COUNT(*) FILTER (WHERE joining_status = 'Offer Declined') AS declined,
       COUNT(*) FILTER (WHERE joining_status = 'No Show')        AS no_show
FROM recruitment_journey WHERE s5_offered = 1 AND req_is_completed = 1
GROUP BY background_verification, document_verification
ORDER BY lost_offers DESC;

-- Q58: DD1 Level 4b - Cleared candidates who still did not join: status and recorded reason.
SELECT joining_status, rejection_reason, COUNT(*) AS lost_offers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_cleared_losses,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY salary_gap_pct) AS median_salary_gap_pct
FROM recruitment_journey
WHERE s5_offered = 1 AND req_is_completed = 1 AND verification_cleared = 1 AND s6_joined = 0
GROUP BY joining_status, rejection_reason ORDER BY lost_offers DESC;

-- Q59: DD2 Level 1 - Completed requisitions against the 45-day target.
SELECT COUNT(*) AS completed_reqs_with_join,
       SUM(exceeds_45_days) AS reqs_over_45,
       ROUND(100.0 * AVG(exceeds_45_days), 2) AS pct_over_45,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) AS median_ttf_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) FILTER (WHERE exceeds_45_days = 1) AS median_ttf_late_reqs,
       SUM(open_positions) AS positions,
       SUM(open_positions) FILTER (WHERE exceeds_45_days = 1) AS positions_in_late_reqs,
       ROUND(100.0 * SUM(open_positions) FILTER (WHERE exceeds_45_days = 1) / SUM(open_positions), 1) AS pct_positions_in_late_reqs
FROM req_outcome WHERE time_to_fill_days IS NOT NULL;

-- Q60: DD2 Level 2 - Breach rate by requisition size band.
SELECT size_band, COUNT(*) AS completed_reqs, SUM(exceeds_45_days) AS reqs_over_45,
       ROUND(100.0 * AVG(exceeds_45_days), 1) AS pct_over_45,
       ROUND(100.0 * SUM(exceeds_45_days) / SUM(SUM(exceeds_45_days)) OVER (), 1) AS share_of_all_breaches_pct,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) AS median_ttf_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY applications) AS median_applications
FROM req_outcome WHERE time_to_fill_days IS NOT NULL
GROUP BY size_band ORDER BY size_band;

-- Q61: DD2 Level 3 - Within small/medium requisitions (<=50 positions), do priority or department explain breaches?
SELECT 'Priority' AS factor, priority AS value, COUNT(*) AS completed_reqs, SUM(exceeds_45_days) AS reqs_over_45,
       ROUND(100.0 * AVG(exceeds_45_days), 1) AS pct_over_45,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) AS median_ttf_days
FROM req_outcome WHERE time_to_fill_days IS NOT NULL AND open_positions <= 50 GROUP BY priority
UNION ALL
SELECT 'Department', department, COUNT(*), SUM(exceeds_45_days), ROUND(100.0 * AVG(exceeds_45_days), 1),
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days)
FROM req_outcome WHERE time_to_fill_days IS NOT NULL AND open_positions <= 50 GROUP BY department
ORDER BY factor, pct_over_45 DESC;

-- Q62: DD2 Level 4 - Stage decomposition of the final hire's journey, late vs on-time requisitions.
WITH last_hire AS (
    SELECT j.job_id, j.days_req_to_application, j.days_app_to_interview, j.days_interview_to_offer, j.days_offer_to_join,
           ROW_NUMBER() OVER (PARTITION BY j.job_id ORDER BY j.joining_date DESC, j.application_id) AS rn
    FROM recruitment_journey AS j WHERE j.s6_joined = 1
)
SELECT CASE WHEN r.exceeds_45_days = 1 THEN 'Over 45 days' ELSE 'Within 45 days' END AS req_group,
       CASE WHEN r.open_positions <= 50 THEN '<=50 positions' ELSE '>50 positions' END AS size_group,
       COUNT(*) AS completed_reqs,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY lh.days_req_to_application) AS med_start_to_last_hire_application,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY lh.days_app_to_interview)   AS med_app_to_interview,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY lh.days_interview_to_offer) AS med_interview_to_offer,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY lh.days_offer_to_join)      AS med_offer_to_join,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.time_to_fill_days)        AS med_time_to_fill
FROM req_outcome AS r
JOIN last_hire AS lh ON lh.job_id = r.job_id AND lh.rn = 1
WHERE r.time_to_fill_days IS NOT NULL
GROUP BY 1, 2 ORDER BY 2, 1 DESC;

-- Q63: DD2 supporting - Hiring pace: joins per week of requisition life, by size band.
SELECT size_band, COUNT(*) AS completed_reqs,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY joins * 7.0 / NULLIF(time_to_fill_days, 0)) AS median_joins_per_week,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY applications * 7.0 / NULLIF(time_to_fill_days, 0)) AS median_applications_per_week,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY open_positions * 1.0 / NULLIF(joins * 7.0 / NULLIF(time_to_fill_days, 0), 0)) AS median_weeks_needed_at_that_pace
FROM req_outcome WHERE time_to_fill_days IS NOT NULL
GROUP BY size_band ORDER BY size_band;


/* =====================================================================================
   SECTION J - PRIORITISATION
   ===================================================================================== */

-- Q64: Prioritisation matrix - every finding scored on loss volume, loss rate and controllability.
WITH f AS (
    SELECT 'F1' AS id, 'Applications rejected at screening, never interviewed' AS finding, 'Application -> Interview' AS stage,
           'applications' AS volume_unit,
           COUNT(*) FILTER (WHERE interview_not_scheduled = 1) AS loss_volume,
           ROUND(100.0 * COUNT(*) FILTER (WHERE interview_not_scheduled = 1) / COUNT(*), 2) AS loss_rate_pct,
           'Sourcing fit (salary, location, eligibility) + candidate follow-up' AS cause_type, 'Medium-High' AS controllability, 'Medium (reasons evenly spread)' AS confidence
    FROM recruitment_journey
    UNION ALL
    SELECT 'F2', 'Offers lost because verification/documents were not cleared', 'Offer -> Joining', 'offers (completed reqs)',
           COUNT(*) FILTER (WHERE verification_cleared = 0 AND s6_joined = 0),
           ROUND(100.0 * COUNT(*) FILTER (WHERE verification_cleared = 0 AND s6_joined = 0) / COUNT(*), 2),
           'Post-offer process + candidate', 'Medium-High', 'Medium (direction of cause unclear)'
    FROM recruitment_journey WHERE s5_offered = 1 AND req_is_completed = 1
    UNION ALL
    SELECT 'F3', 'Applications worked on requisitions later cancelled', 'All stages', 'applications',
           COUNT(*) FILTER (WHERE req_status = 'Cancelled'),
           ROUND(100.0 * COUNT(*) FILTER (WHERE req_status = 'Cancelled') / COUNT(*), 2),
           'Client decision; pipeline handling internal', 'Medium', 'High'
    FROM recruitment_journey
    UNION ALL
    SELECT 'F4', 'Interview no-shows', 'Application -> Interview', 'applications',
           COUNT(*) FILTER (WHERE interview_no_show = 1),
           ROUND(100.0 * COUNT(*) FILTER (WHERE interview_no_show = 1) / COUNT(*), 2),
           'Candidate behaviour (influenceable)', 'Medium', 'High'
    FROM recruitment_journey
    UNION ALL
    SELECT 'F5', 'Offers more than 5% below candidate expectation (lost)', 'Offer -> Joining', 'offers (completed reqs)',
           COUNT(*) FILTER (WHERE salary_gap_band LIKE '1.%' AND s6_joined = 0),
           ROUND(100.0 - 100.0 * SUM(s6_joined) FILTER (WHERE salary_gap_band LIKE '1.%') / COUNT(*) FILTER (WHERE salary_gap_band LIKE '1.%'), 2),
           'Offer design within client budget', 'Medium', 'Medium (overlaps with verification)'
    FROM recruitment_journey WHERE s5_offered = 1 AND req_is_completed = 1
    UNION ALL
    SELECT 'F6', 'Interviewed candidates not selected', 'Interview -> Selection', 'applications',
           COUNT(*) FILTER (WHERE s4_selected = 0),
           ROUND(100.0 * COUNT(*) FILTER (WHERE s4_selected = 0) / COUNT(*), 2),
           'Candidate quality / fit', 'Low-Medium', 'High'
    FROM recruitment_journey WHERE s3_interviewed = 1
    UNION ALL
    SELECT 'F7', 'Completed requisitions over 45 days (positions affected)', 'Requisition -> Joining', 'open positions',
           SUM(open_positions) FILTER (WHERE exceeds_45_days = 1), ROUND(100.0 * AVG(exceeds_45_days), 2),
           'Requisition volume vs sourcing pace; unrealistic plans', 'Medium', 'High'
    FROM req_outcome WHERE time_to_fill_days IS NOT NULL
    UNION ALL
    SELECT 'F8', 'Recruiter conversion gaps (raw)', 'All stages', 'n/a',
           NULL, NULL, 'Requisition mix (status, size, department)', 'Low', 'Low (disappears after adjustment)'
    UNION ALL
    SELECT 'F9', 'Application source differences', 'All stages', 'n/a',
           NULL, NULL, 'Channel', 'Low', 'High (differences are small)'
)
SELECT id, finding, stage, volume_unit, loss_volume, loss_rate_pct, cause_type, controllability, confidence,
       CASE WHEN loss_volume >= 20000 THEN 'High volume' WHEN loss_volume >= 5000 THEN 'Medium volume'
            WHEN loss_volume IS NULL THEN 'n/a' ELSE 'Low volume' END AS volume_tier,
       CASE WHEN loss_rate_pct >= 25 THEN 'High rate' WHEN loss_rate_pct >= 10 THEN 'Medium rate'
            WHEN loss_rate_pct IS NULL THEN 'n/a' ELSE 'Low rate' END AS rate_tier,
       CASE WHEN controllability IN ('High', 'Medium-High') AND loss_volume >= 20000 THEN 'Priority 1 - act now'
            WHEN controllability IN ('High', 'Medium-High', 'Medium') AND loss_volume >= 5000 THEN 'Priority 2 - plan'
            WHEN loss_volume IS NULL THEN 'Monitor - no action on current evidence'
            ELSE 'Priority 3 - monitor' END AS priority
FROM f ORDER BY id;


/* =====================================================================================
   SECTION K - VALIDATION SUITE (every row must return PASS)
   ===================================================================================== */

-- Q65: Validate source record counts against the CSV files.
SELECT 'Requisition rows loaded' AS check_name, 1800 AS expected, (SELECT COUNT(*) FROM raw_requisition) AS actual
UNION ALL SELECT 'Application rows loaded', 200355, (SELECT COUNT(*) FROM raw_application)
UNION ALL SELECT 'Calendar rows loaded', 1096, (SELECT COUNT(*) FROM raw_calendar);

-- Q66: Validate grain, duplicate IDs and join multiplication in the journey table.
SELECT 'Journey rows = raw application rows' AS check_name, (SELECT COUNT(*) FROM raw_application) AS expected, (SELECT COUNT(*) FROM recruitment_journey) AS actual
UNION ALL SELECT 'Duplicate application IDs in journey', 0, (SELECT COUNT(*) - COUNT(DISTINCT application_id) FROM recruitment_journey)
UNION ALL SELECT 'Journey rows without a matched requisition', 0, (SELECT COUNT(*) FROM recruitment_journey WHERE req_status IS NULL)
UNION ALL SELECT 'req_outcome rows = requisitions', 1800, (SELECT COUNT(*) FROM req_outcome)
UNION ALL SELECT 'Applications summed over req_outcome = journey rows', (SELECT COUNT(*) FROM recruitment_journey), (SELECT SUM(applications) FROM req_outcome)
UNION ALL SELECT 'seg_app_long rows = 5 x applications', 5 * (SELECT COUNT(*) FROM recruitment_journey), (SELECT COUNT(*) FROM seg_app_long);

-- Q67: Validate funnel reconciliation and stage-conversion reconciliation.
SELECT 'Sum of stage drop-offs = applications - joins' AS check_name,
       (SELECT COUNT(*) - SUM(s6_joined) FROM recruitment_journey) AS expected,
       (SELECT SUM(dropoff_volume) FROM funnel_all WHERE grain = 'application') AS actual
UNION ALL SELECT 'Product of stage conversions = overall conversion (x10000, rounded)',
       (SELECT ROUND(10000.0 * SUM(s6_joined) / COUNT(*)) FROM recruitment_journey),
       (SELECT ROUND(10000.0 * EXP(SUM(LN(progressed * 1.0 / entering)))) FROM funnel_all WHERE grain = 'application' AND progressed IS NOT NULL)
UNION ALL SELECT 'Records violating stage nesting', 0,
       (SELECT COUNT(*) FROM recruitment_journey WHERE s3_interviewed > s2_applied OR s4_selected > s3_interviewed OR s5_offered > s4_selected OR s6_joined > s5_offered)
UNION ALL SELECT 'Segment joins summed per dimension = total joins (5 dimensions)',
       5 * (SELECT SUM(s6_joined) FROM recruitment_journey), (SELECT SUM(joins) FROM segment_perf);

-- Q68: Validate joining counts against the requisition Actual_Hires field and cancelled requisitions.
SELECT 'Joins in journey = SUM(Actual_Hires)' AS check_name, (SELECT SUM(actual_hires) FROM req_clean) AS expected, (SELECT SUM(s6_joined) FROM recruitment_journey) AS actual
UNION ALL SELECT 'Requisitions where joins <> Actual_Hires', 0, (SELECT COUNT(*) FROM req_outcome WHERE joins <> actual_hires)
UNION ALL SELECT 'Joins on cancelled requisitions', 0, (SELECT SUM(joins) FROM req_outcome WHERE is_cancelled = 1)
UNION ALL SELECT 'Joined records lacking a joining date', 0, (SELECT COUNT(*) FROM recruitment_journey WHERE joining_status = 'Joined' AND joining_date IS NULL)
UNION ALL SELECT 'Accepted-offer proxy is not counted as a join (non-declined offers > joins)', 1,
       (SELECT CASE WHEN COUNT(*) FILTER (WHERE s5_offered = 1 AND joining_status <> 'Offer Declined') > SUM(s6_joined) THEN 1 ELSE 0 END FROM recruitment_journey);

-- Q69: Validate the median calculation (PERCENTILE_CONT vs an exact ROW_NUMBER median).
WITH v AS (
    SELECT time_to_fill_days AS x, ROW_NUMBER() OVER (ORDER BY time_to_fill_days) AS rn, COUNT(*) OVER () AS n
    FROM req_outcome WHERE time_to_fill_days IS NOT NULL
), rn_median AS (
    SELECT AVG(x) AS m FROM v WHERE rn IN ((n + 1) / 2, (n + 2) / 2)
), h AS (
    SELECT days_req_to_join AS x, ROW_NUMBER() OVER (ORDER BY days_req_to_join) AS rn, COUNT(*) OVER () AS n
    FROM recruitment_journey WHERE s6_joined = 1
), h_median AS (
    SELECT AVG(x) AS m FROM h WHERE rn IN ((n + 1) / 2, (n + 2) / 2)
)
SELECT 'Requisition time-to-fill median' AS check_name,
       (SELECT m FROM rn_median) AS expected,
       (SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY time_to_fill_days) FROM req_outcome) AS actual
UNION ALL
SELECT 'Hire-level time-to-fill median', (SELECT m FROM h_median),
       (SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_req_to_join) FROM recruitment_journey WHERE s6_joined = 1);

-- Q70: Validate the 45-day threshold is applied consistently (strictly greater than 45 days = breach).
SELECT 'Breaches via flag = breaches via direct date arithmetic' AS check_name,
       (SELECT COUNT(*) FROM req_outcome WHERE is_completed = 1 AND joins > 0 AND DATE_DIFF('day', req_start_date, last_join_date) > 45) AS expected,
       (SELECT SUM(exceeds_45_days) FROM req_outcome) AS actual
UNION ALL SELECT 'Requisitions at exactly 45 days counted as on target', 0,
       (SELECT COUNT(*) FROM req_outcome WHERE time_to_fill_days = 45 AND exceeds_45_days = 1)
UNION ALL SELECT 'Time to fill only calculated for completed reqs with a join', 0,
       (SELECT COUNT(*) FROM req_outcome WHERE time_to_fill_days IS NOT NULL AND (is_completed = 0 OR joins = 0))
UNION ALL SELECT 'Last join date = Closing_Date for completed requisitions', (SELECT COUNT(*) FROM req_outcome WHERE is_completed = 1),
       (SELECT COUNT(*) FROM req_outcome WHERE is_completed = 1 AND last_join_date = closing_date);
