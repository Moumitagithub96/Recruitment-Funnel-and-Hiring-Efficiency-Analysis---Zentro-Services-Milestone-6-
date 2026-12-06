// Build Zentro_Recruitment_Funnel_Analysis_Final_Presentation.pptx from the SQL result sets.
// Run after run_analysis.py, from the "Projects/Milestone 6" folder:
//     node output/03_Supporting_Analysis/build_deck.js
// Requires pptxgenjs (npm install pptxgenjs). Every number and chart below is read from
// output/03_Supporting_Analysis/query_results/<Qnn>.csv - nothing is typed in by hand
// except labels and the analyst commentary, which quotes those same values.
const fs = require("fs");
const path = require("path");
const pptxgen = require("pptxgenjs");

const ROOT = path.resolve(__dirname, "..", "..");
const RES = path.join(__dirname, "query_results");
const OUTDIR = path.join(ROOT, "output", "02_Presentation");
const OUTFILE = path.join(OUTDIR, "Zentro_Recruitment_Funnel_Analysis_Final_Presentation.pptx");

// ---------- CSV helpers ----------
function parseCSV(text) {
  const rows = []; let row = [], f = "", q = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) { if (c === '"') { if (text[i + 1] === '"') { f += '"'; i++; } else q = false; } else f += c; }
    else if (c === '"') q = true;
    else if (c === ",") { row.push(f); f = ""; }
    else if (c === "\n") { row.push(f); rows.push(row); row = []; f = ""; }
    else if (c !== "\r") f += c;
  }
  if (f.length || row.length) { row.push(f); rows.push(row); }
  const [h, ...body] = rows;
  return body.filter(r => r.length === h.length).map(r => Object.fromEntries(h.map((k, j) => {
    const v = r[j]; const n = Number(v); return [k, v === "" ? null : (isNaN(n) ? v : n)];
  })));
}
const Q = id => parseCSV(fs.readFileSync(path.join(RES, id + ".csv"), "utf8"));
const kpi = Object.fromEntries(Q("Q22").map(r => [r.metric, r.value]));
const fmt = n => Math.round(n).toLocaleString("en-US");
const pct = (n, d = 1) => Number(n).toFixed(d) + "%";

// ---------- theme ----------
const THEME = {
  name: "Zentro Analysis",
  headFontFace: "Cambria",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "1B1B1B", lt1: "FFFFFF", dk2: "1F3A5F", lt2: "F2F4F7",
    accent1: "1F3A5F", accent2: "C8702A", accent3: "8C9BAB", accent4: "4F7FAF",
    accent5: "CBD5DF", accent6: "5E8C61", hlink: "4F7FAF", folHlink: "6A4CE2",
  },
};
const HEX = { navy: "1F3A5F", amber: "C8702A", grey: "A9B5C1", blue: "4F7FAF", ink: "1B1B1B", sub: "5A6470", grid: "E3E7EC", pale: "F2F4F7" };

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 13.333 x 7.5 in
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
pres.title = "Recruitment Funnel and Hiring Efficiency Analysis";
pres.subject = "Zentro Services - Milestone 6";
const C = pres.SchemeColor;

pres.defineSlideMaster({
  title: "COVER",
  background: { color: HEX.navy },
  objects: [],
  slideNumber: undefined,
});
pres.defineSlideMaster({
  title: "CONTENT",
  background: { color: "FFFFFF" },
  margin: [0.5, 0.6, 0.6, 0.6],
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.35, w: 12.1, h: 0.85, fontFace: "Cambria", fontSize: 28, bold: true, color: C.text2, valign: "middle", margin: 0 }, text: "" } },
    { text: { text: "Zentro Services  |  Recruitment Funnel and Hiring Efficiency Analysis", options: { x: 0.6, y: 7.05, w: 8, h: 0.3, fontSize: 9, color: "7A8490", fontFace: "Calibri", margin: 0 } } },
  ],
  slideNumber: { x: 12.2, y: 7.05, w: 0.5, h: 0.3, fontSize: 9, color: "7A8490", fontFace: "Calibri", align: "right" },
});

let slideNo = 0;
function content(title, section) {
  const s = pres.addSlide({ masterName: "CONTENT", sectionTitle: section });
  s.addText(title, { placeholder: "title" });
  slideNo++;
  return s;
}
function source(s, text) {
  s.addText("Source: " + text, { x: 0.6, y: 6.7, w: 12.1, h: 0.3, fontSize: 10, color: "7A8490", italic: true, margin: 0, isTextBox: true, objectName: "source" });
}
function para(s, runs, opt) {
  s.addText(runs, Object.assign({ fontSize: 14, color: HEX.ink, valign: "top", margin: 0, isTextBox: true, paraSpaceAfter: 6 }, opt));
}
function bullets(items, size = 14) {
  return items.map((t, i) => ({ text: t, options: { bullet: { indent: 14 }, breakLine: i < items.length - 1, fontSize: size } }));
}
function stat(s, x, y, w, h, value, label, accent, size) {
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, fill: { color: HEX.pale }, line: { color: HEX.pale }, rectRadius: 0.08, objectName: "stat card" });
  s.addText(value, { x: x + 0.2, y: y + 0.12, w: w - 0.4, h: h * 0.5, fontSize: size || 30, bold: true, fontFace: "Cambria", color: accent ? HEX.amber : HEX.navy, margin: 0, valign: "bottom", isTextBox: true });
  s.addText(label, { x: x + 0.2, y: y + h * 0.58, w: w - 0.4, h: h * 0.38, fontSize: 12, color: HEX.sub, margin: 0, valign: "top", isTextBox: true });
}
function card(s, x, y, w, h, head, body, opts = {}) {
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, fill: { color: opts.fill || HEX.pale }, line: { color: opts.fill || HEX.pale }, rectRadius: 0.08, objectName: "card" });
  s.addText(head, { x: x + 0.2, y: y + 0.15, w: w - 0.4, h: 0.4, fontSize: 15, bold: true, color: opts.headColor || HEX.navy, margin: 0, isTextBox: true });
  s.addText(body, { x: x + 0.2, y: y + 0.6, w: w - 0.4, h: h - 0.75, fontSize: opts.size || 13, color: HEX.ink, margin: 0, valign: "top", isTextBox: true, paraSpaceAfter: 4 });
}
function chartOpts(extra) {
  return Object.assign({
    showTitle: true, titleFontSize: 13, titleColor: HEX.ink, titleFontFace: "+mn-lt",
    catAxisLabelColor: HEX.sub, valAxisLabelColor: HEX.sub, catAxisLabelFontSize: 11, valAxisLabelFontSize: 10,
    catAxisLabelFontFace: "+mn-lt", valAxisLabelFontFace: "+mn-lt",
    valGridLine: { color: HEX.grid, size: 0.75 }, catGridLine: { style: "none" },
    showValue: true, dataLabelFontSize: 10, dataLabelColor: HEX.ink, dataLabelFontFace: "+mn-lt",
    showLegend: false, legendFontSize: 11, legendFontFace: "+mn-lt", legendColor: HEX.sub,
    valAxisLineShow: false, catAxisLineShow: true,
  }, extra);
}
function table(s, header, rows, opt) {
  const head = header.map(h => ({ text: h, options: { bold: true, color: "FFFFFF", fill: { color: HEX.navy }, fontSize: opt.fontSize || 11 } }));
  const body = rows.map((r, i) => r.map(v => ({ text: String(v), options: { fontSize: opt.fontSize || 11, color: HEX.ink, fill: { color: i % 2 ? "FFFFFF" : HEX.pale } } })));
  s.addTable([head, ...body], Object.assign({ border: { type: "solid", pt: 0.5, color: "D5DBE1" }, margin: 0.05, valign: "middle", fontFace: "Calibri" }, opt));
}

// ================= DATA =================
const funnel = Q("Q25");
const funnelC = Q("Q26");
const reqStatus = Q("Q21");
const losses = Q("Q27");
const major = Q("Q32");
const sens = Q("Q33");
const quarterly = Q("Q30");
const yearly = Q("Q31");
const monthly = Q("Q29");
const srcRows = Q("Q36");
const sourceC = Q("Q37");
const recAdj = Q("Q41");
const recTTF = Q("Q42");
const recRaw = Q("Q38");
const recMix = Q("Q39");
const dept = Q("Q43");
const loc = Q("Q45");
const role = Q("Q46");
const stageMed = Q("Q48");
const joinedStages = Q("Q49")[0];
const ageing = Q("Q51");
const sizeBreach = Q("Q60");
const plan = Q("Q53");
const dd1L1 = Q("Q54");
const dd1L2 = Q("Q55");
const dd1L3 = Q("Q56");
const dd1L4 = Q("Q57");
const dd2L1 = Q("Q59")[0];
const dd2L3 = Q("Q61");
const dd2L4 = Q("Q62");
const pace = Q("Q63");
const prio = Q("Q64");
const dq = Object.fromEntries(Q("Q18").map(r => [r.rule_name, r.affected_rows]));

const F = Object.fromEntries(funnel.map(r => [r.stage, r]));
const overall = kpi["Overall application-to-join conversion %"];
const completedOverall = funnelC.find(r => r.stage.startsWith("Overall"));
const offerC = funnelC.find(r => r.stage === "Offer");
const sumBy = (rows, f) => rows.reduce((a, r) => a + f(r), 0);
const appLoss = losses.filter(r => r.transition === "Application -> Interview");
const fitReasons = ["Salary Issue", "Location Issue", "Not Eligible"];
const notSchedFit = sumBy(appLoss.filter(r => r.outcome === "Not Scheduled" && fitReasons.includes(r.recorded_reason)), r => r.applications);
const notSched = sumBy(appLoss.filter(r => r.outcome === "Not Scheduled"), r => r.applications);
const noShow = sumBy(appLoss.filter(r => r.outcome === "No Show"), r => r.applications);
const cancelled = reqStatus.find(r => r.req_status === "Cancelled");
const cleared = dd1L3.find(r => r.verification_group && r.verification_group.startsWith("BGV") && r.salary_gap_band === null);
const notCleared = dd1L3.find(r => r.verification_group && r.verification_group.startsWith("Not") && r.salary_gap_band === null);
const offersCompleted = dd1L3.find(r => r.verification_group === null);
const notClearedShare = 100 * notCleared.lost_offers / offersCompleted.lost_offers;
const salaryLow = dd1L2[0], salaryHigh = dd1L2[3];
const adjMin = Math.min(...recAdj.map(r => r.observed_to_expected_ratio));
const adjMax = Math.max(...recAdj.map(r => r.observed_to_expected_ratio));
const rawMin = recAdj.reduce((a, r) => r.raw_conversion_all_reqs_pct < a.raw_conversion_all_reqs_pct ? r : a);
const rawMax = recAdj.reduce((a, r) => r.raw_conversion_all_reqs_pct > a.raw_conversion_all_reqs_pct ? r : a);
const srcMin = srcRows[srcRows.length - 1], srcMax = srcRows[0];
const big = sizeBreach.find(r => r.size_band.startsWith("4"));
const small = sizeBreach.find(r => r.size_band.startsWith("1"));
const planAll = plan.find(r => r.size_band === null);
const openOver45 = kpi["Open requisitions already older than 45 days (at 2026-12-31)"];

// ================= SLIDES =================
// 1 Cover
pres.addSection({ title: "Introduction" });
{
  const s = pres.addSlide({ masterName: "COVER", sectionTitle: "Introduction" }); slideNo++;
  s.addText("Recruitment Funnel and Hiring Efficiency Analysis", { x: 0.8, y: 2.0, w: 11.5, h: 1.4, fontFace: "Cambria", fontSize: 40, bold: true, color: "FFFFFF", margin: 0, isTextBox: true });
  s.addText("An End-to-End Assessment of Talent Acquisition Performance at Zentro Services", { x: 0.8, y: 3.45, w: 11.5, h: 0.6, fontSize: 20, color: "CBD5DF", margin: 0, isTextBox: true });
  s.addText(`Milestone 6  |  ${fmt(kpi["Total requisitions"])} requisitions  |  ${fmt(kpi["Total applications"])} applications  |  Jan 2024 - Dec 2026`, { x: 0.8, y: 5.6, w: 11.5, h: 0.4, fontSize: 14, color: "CBD5DF", margin: 0, isTextBox: true });
  s.addText("Analysis in DuckDB SQL; every figure traces to a numbered query in Zentro_Recruitment_Funnel_Analysis.sql", { x: 0.8, y: 6.05, w: 11.5, h: 0.4, fontSize: 12, color: "8C9BAB", italic: true, margin: 0, isTextBox: true });
}

// 2 Executive summary
{
  const s = content("Executive summary", "Introduction");
  stat(s, 0.6, 1.4, 2.85, 1.5, pct(overall), "of applications end in an actual join (64,966 of 200,355)");
  stat(s, 3.7, 1.4, 2.85, 1.5, pct(F.Application.share_of_total_losses_pct, 0), "of all losses happen before interview, mostly screen-outs", true);
  stat(s, 6.8, 1.4, 2.85, 1.5, pct(notClearedShare, 0), "of lost offers (completed reqs) had verification or documents not cleared", true);
  stat(s, 9.9, 1.4, 2.8, 1.5, pct(kpi["Completed requisitions exceeding 45 days %"]), "of completed requisitions miss the 45-day target");
  para(s, bullets([
    `Losses are concentrated in two places: screening before interview (${fmt(F.Application.dropoff_volume)} applications) and the offer-to-join step (${fmt(F.Offer.dropoff_volume)} offers). Interviews and offer release are fast and convert well.`,
    `Verification is a hard gate: offers with background and documents cleared join at ${pct(cleared.offer_to_join_pct)}, every other offer at 0%. Offers more than 5% below the candidate's expectation join at ${pct(salaryLow.offer_to_join_pct)} vs ${pct(salaryHigh.offer_to_join_pct)} when 5%+ above.`,
    `The 45-day misses are a volume problem: ${pct(small.pct_over_45)} of requisitions with up to 20 positions breach, against ${pct(big.pct_over_45, 0)} of those with 200+. Planned closing dates (median ${planAll.median_planned_days} days) are half the actual ${planAll.median_actual_days}.`,
    `Source and recruiter differences are small once requisition mix is controlled; neither is where the improvement lies.`,
  ], 16), { x: 0.6, y: 3.25, w: 12.1, h: 3.3 });
  source(s, "Q22, Q25, Q32, Q53, Q55-Q57, Q60, Q41");
}

// 3 Business context
{
  const s = content("Business context and the questions this analysis answers", "Introduction");
  para(s, [{ text: `Zentro fills high-volume, mostly frontline roles (delivery riders, warehouse associates, drivers, helpers) for ${20} client companies across 27 cities. Between January 2024 and December 2026 it raised ${fmt(kpi["Total requisitions"])} requisitions for ${fmt(kpi["Total open positions"])} positions and hired ${fmt(kpi["Actual joins"])} people, a position fill rate of ${pct(kpi["Position fill rate % (hires / open positions, all reqs)"])}. Leadership wants to know where that gap comes from and what Talent Acquisition can change.`, options: { fontSize: 15 } }], { x: 0.6, y: 1.35, w: 12.1, h: 1.2 });
  const qs = ["Where are candidates lost?", "Which stages create the longest delays?", "Which sources produce joins, not just applications?", "Do recruiter differences survive role, department and location?", "Does the salary expectation gap explain offer drop-offs?", "Do verification and training add delay?", "Why do requisitions miss the 45-day target?", "What should Talent Acquisition do?"];
  qs.forEach((q, i) => {
    const col = i % 4, row = Math.floor(i / 4);
    const x = 0.6 + col * 3.05, y = 2.85 + row * 1.85;
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w: 2.85, h: 1.6, fill: { color: HEX.pale }, line: { color: HEX.pale }, rectRadius: 0.08 });
    s.addShape(pres.shapes.OVAL, { x: x + 0.2, y: y + 0.2, w: 0.5, h: 0.5, fill: { color: HEX.navy }, line: { color: HEX.navy } });
    s.addText(String(i + 1), { x: x + 0.2, y: y + 0.2, w: 0.5, h: 0.5, fontSize: 15, bold: true, color: "FFFFFF", align: "center", valign: "middle", margin: 0, isTextBox: true });
    s.addText(q, { x: x + 0.85, y: y + 0.18, w: 1.85, h: 1.3, fontSize: 13, color: HEX.ink, valign: "top", margin: 0, isTextBox: true });
  });
  source(s, "Q21, Q22");
}

// 4 Dataset overview
pres.addSection({ title: "Data and method" });
{
  const s = content("Three source files, one application-level journey", "Data and method");
  card(s, 0.6, 1.4, 3.9, 2.3, "Fact_Requisition.csv", `1,800 rows x 24 columns\nKey: Job_ID (unique)\nStatus, priority, department, location, recruiter, open positions, start / expected / closing dates`);
  card(s, 4.7, 1.4, 3.9, 2.3, "Fact_Interview.csv", `200,355 rows x 32 columns\nKey: Candidate_ID (unique per row)\nSource, interview, selection, offer, salary, verification, training and joining fields`);
  card(s, 8.8, 1.4, 3.9, 2.3, "Dim_Calendar.csv", `1,096 rows x 13 columns\nKey: Date (2024-01-01 to 2026-12-31)\nUsed for month and quarter grouping`);
  para(s, bullets([
    "Each Fact_Interview row is one application to one requisition. Candidate_ID never repeats, so it identifies an application, not a person; the analysis grain is the application.",
    "Every application links to a requisition and every requisition has applications (0 orphans either way). Joins per requisition equal Actual_Hires for all 1,800 requisitions.",
    "No duplicate keys, no failed date conversions and no out-of-sequence dates were found. 7 phone numbers appear on two applications (possible repeat applicants) and are kept.",
    `Issues kept and flagged, not deleted: ${fmt(dq["Offers made against cancelled requisitions"])} offers on cancelled requisitions, ${fmt(dq["Application received after requisition closing date"])} applications after closing, ${fmt(dq["Requisitions marked Filled but hires below open positions"])} "Filled" requisitions below full headcount, ${fmt(dq["Dates later than the analysis date (2026-12-04)"])} records dated after 4 Dec 2026.`,
  ], 14), { x: 0.6, y: 4.0, w: 12.1, h: 2.6 });
  source(s, "Q02, Q05, Q08, Q09, Q10, Q17, Q18, Q68");
}

// 5 Data model
{
  const s = content("Data model and the recruitment journey", "Data and method");
  const box = (x, y, w, h, t, b, fill) => {
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, fill: { color: fill || HEX.pale }, line: { color: HEX.navy, width: 1 }, rectRadius: 0.06 });
    s.addText([{ text: t, options: { bold: true, fontSize: 13, color: HEX.navy, breakLine: true } }, { text: b, options: { fontSize: 11, color: HEX.ink } }], { x: x + 0.1, y: y + 0.05, w: w - 0.2, h: h - 0.1, margin: 0, valign: "middle", isTextBox: true });
  };
  box(0.6, 1.5, 3.1, 1.1, "req_clean (1,800)", "Job_ID, status, size band, priority, dept, location, recruiter");
  box(0.6, 3.3, 3.1, 1.1, "Dim_Calendar (1,096)", "Date -> month, quarter");
  box(5.0, 2.4, 3.3, 1.3, "recruitment_journey (200,355)", "One row per application; LEFT JOINs keep every drop-off with NULL later stages");
  box(9.5, 1.2, 3.2, 0.8, "agg_interview (200,355)", "first date, rounds, status");
  box(9.5, 2.2, 3.2, 0.8, "agg_offer (110,049)", "offer date, offered salary");
  box(9.5, 3.2, 3.2, 0.8, "agg_post_offer (110,049)", "verification, training, joining");
  s.addShape(pres.shapes.LINE, { x: 3.7, y: 2.05, w: 1.3, h: 0.8, line: { color: HEX.sub, width: 1.25, endArrowType: "triangle" } });
  s.addShape(pres.shapes.LINE, { x: 3.7, y: 3.85, w: 1.3, h: -0.6, line: { color: HEX.sub, width: 1.25, endArrowType: "triangle" } });
  [1.6, 2.6, 3.6].forEach(y => s.addShape(pres.shapes.LINE, { x: 8.3, y: 3.05, w: 1.2, h: y - 3.05, line: { color: HEX.sub, width: 1.25, beginArrowType: "triangle" } }));
  const card9 = Q("Q09")[0];
  s.addText(`1 requisition : many applications (min ${card9.min_rows}, median ${card9.median_rows}, max ${fmt(card9.max_rows)}). Event tables are reduced to one row per application before joining, so row counts stay at 200,355 at every step.`, { x: 0.6, y: 4.6, w: 12.1, h: 0.5, fontSize: 12, color: HEX.sub, margin: 0, isTextBox: true });
  const stages = ["Requisition", "Application", "Interview", "Selection", "Offer", "Joining"];
  stages.forEach((t, i) => {
    s.addShape(pres.shapes.CHEVRON, { x: 0.6 + i * 2.03, y: 5.3, w: 2.0, h: 0.9, fill: { color: i === 0 ? HEX.grey : HEX.navy }, line: { color: "FFFFFF" } });
    s.addText(t, { x: 0.85 + i * 2.03, y: 5.3, w: 1.55, h: 0.9, fontSize: 13, bold: true, color: "FFFFFF", align: "center", valign: "middle", margin: 0, isTextBox: true });
  });
  source(s, "Q09, Q11-Q17");
}

// 6 Stage definitions
{
  const s = content("Funnel stage definitions used throughout", "Data and method");
  table(s, ["Stage", "Source table / column", "Condition (actual values)", "Stage date", "Missing / duplicates"], [
    ["1 Requisition", "Fact_Requisition.Job_ID", "Every requisition; status kept separate (Filled 972, Closed 417, Open 267, Cancelled 144)", "Recruitment_Start_Date", "None missing; Job_ID unique"],
    ["2 Application", "Fact_Interview.Candidate_ID", "Every row (200,355)", "Application_Date", "None missing; ID unique"],
    ["3 Interview", "Interview_Status", "= 'Completed'. 'No Show' and 'Not Scheduled' are losses", "Interview_Date", "Date NULL when not scheduled"],
    ["4 Selection", "Final_Status", "= 'Selected'. 'Rejected' and 'Waitlisted' are losses", "none (offer date used)", "No separate selection date exists"],
    ["5 Offer", "Offer_Date", "NOT NULL (every Selected row has one; no offer without selection)", "Offer_Date", "Max 1 offer per application"],
    ["6 Joining", "Joining_Status + Joining_Date", "= 'Joined' AND date present. Accepted-but-not-joined is never counted", "Joining_Date", "NULL when not joined"],
  ], { x: 0.6, y: 1.4, w: 12.1, colW: [1.55, 2.4, 4.35, 1.9, 1.9], fontSize: 11 });
  para(s, bullets([
    "Time to fill = requisition start to the last actual join, for Filled/Closed requisitions only (last join equals Closing_Date for all 1,389). Open requisitions get an age, not a time to fill.",
    "There is no offer-acceptance field. 'Offer not explicitly declined' (89,909) is reported as a proxy and is never treated as a join.",
    "Medians use PERCENTILE_CONT(0.5), checked against an exact ROW_NUMBER median (Q69).",
  ], 13), { x: 0.6, y: 5.05, w: 12.1, h: 1.55 });
  source(s, "Q06, Q11-Q16, Q20, Q69, Q70");
}

// 7 Baseline KPIs
pres.addSection({ title: "Funnel" });
{
  const s = content("Baseline: one in three applications becomes a hire", "Funnel");
  const st = [[fmt(kpi["Total applications"]), "applications"], [fmt(kpi["Interviews completed"]), "interviews completed"], [fmt(kpi["Offers issued"]), "offers (= selections)"], [fmt(kpi["Actual joins"]), "actual joins"]];
  st.forEach((v, i) => stat(s, 0.6 + i * 1.6, 1.4, 1.5, 1.35, v[0], v[1], false, 20));
  stat(s, 0.6, 2.95, 3.1, 1.35, pct(overall, 2), "application-to-join conversion");
  stat(s, 3.8, 2.95, 3.1, 1.35, kpi["Median time to fill, days (completed reqs, start to last join)"] + " days", "median time to fill (completed reqs)");
  stat(s, 0.6, 4.5, 3.1, 1.35, pct(kpi["Completed requisitions exceeding 45 days %"]), `of completed reqs over 45 days (${fmt(kpi["Completed requisitions exceeding 45 days"])} of 1,389)`, true);
  stat(s, 3.8, 4.5, 3.1, 1.35, fmt(openOver45), "of 267 open reqs already older than 45 days", true);
  s.addChart(pres.charts.BAR, [{ name: "Requisitions", labels: reqStatus.map(r => r.req_status), values: reqStatus.map(r => r.requisitions) }],
    chartOpts({ x: 7.3, y: 1.4, w: 5.4, h: 2.6, barDir: "col", chartColors: [HEX.navy], title: "Requisitions by status", dataLabelFormatCode: "[$-409]#,##0", valAxisHidden: true, valGridLine: { style: "none" } }));
  table(s, ["Status", "Position fill", "App-to-join"], reqStatus.map(r => [r.req_status, pct(r.position_fill_pct), pct(r.app_to_join_pct)]), { x: 7.3, y: 4.2, w: 5.4, colW: [1.8, 1.8, 1.8], fontSize: 12 });
  s.addText("Cancelled requisitions still received 18,752 applications and 10,222 offers, none of which could convert.", { x: 7.3, y: 6.0, w: 5.4, h: 0.6, fontSize: 12, color: HEX.sub, margin: 0, isTextBox: true });
  source(s, "Q21, Q22");
}

// 8 End-to-end funnel
{
  const s = content("End-to-end funnel: two steps account for 87% of all losses", "Funnel");
  const st = funnel.filter(r => r.grain === "application");
  s.addChart(pres.charts.BAR, [{ name: "Applications reaching stage", labels: st.map(r => r.stage), values: st.map(r => r.entering) }],
    chartOpts({ x: 0.6, y: 1.35, w: 6.4, h: 4.2, barDir: "bar", catAxisOrientation: "maxMin", chartColors: [HEX.navy], title: "Applications reaching each stage (n = 200,355)", dataLabelFormatCode: "[$-409]#,##0", dataLabelPosition: "outEnd", valAxisHidden: true, valGridLine: { style: "none" }, barGapWidthPct: 45 }));
  table(s, ["Stage", "Entering", "Progressed", "Conv. %", "Drop-off %", "Drop-off vol.", "Share of losses"],
    funnel.map(r => [r.stage + (r.grain === "requisition" ? " (reqs)" : ""), fmt(r.entering), r.progressed === null ? "-" : fmt(r.progressed), r.conversion_pct === null ? "-" : r.conversion_pct.toFixed(1), r.dropoff_pct === null ? "-" : r.dropoff_pct.toFixed(1), r.dropoff_volume === null ? "-" : fmt(r.dropoff_volume), r.share_of_total_losses_pct === null ? "-" : pct(r.share_of_total_losses_pct)]),
    { x: 7.2, y: 1.45, w: 5.5, colW: [1.15, 0.8, 0.85, 0.6, 0.65, 0.75, 0.7], fontSize: 10 });
  para(s, bullets([
    `Application to interview loses ${pct(F.Application.dropoff_pct)} (${fmt(F.Application.dropoff_volume)}); offer to join loses ${pct(F.Offer.dropoff_pct)} (${fmt(F.Offer.dropoff_volume)}).`,
    `Selection and offer are the same event in this data: all ${fmt(F.Selection.entering)} selected candidates received an offer.`,
    `On completed requisitions only, conversion is ${pct(completedOverall.conversion_pct)} and offer-to-join ${pct(offerC.conversion_pct)}: cancelled and still-open requisitions pull the headline down.`,
  ], 12), { x: 7.2, y: 4.3, w: 5.5, h: 2.3 });
  source(s, "Q24-Q26, Q28 (stage losses reconcile to 135,389 = applications - joins)");
}

// 9 Trends
{
  const s = content("Trend: conversion is drifting down slowly; speed is flat", "Funnel");
  const labs = quarterly.map(r => r.start_quarter);
  s.addChart(pres.charts.LINE, [
    { name: "Offer to join %", labels: labs, values: quarterly.map(r => r.offer_to_join_pct) },
    { name: "Application to join %", labels: labs, values: quarterly.map(r => r.overall_conversion_pct) },
  ], chartOpts({ x: 0.6, y: 1.35, w: 7.4, h: 4.0, chartColors: [HEX.amber, HEX.navy], lineSize: 2, lineDataSymbolSize: 7, title: "Completed requisitions by start quarter (n = 1,389 reqs)", showValue: false, showLegend: true, legendPos: "b", valAxisMinVal: 0, valAxisMaxVal: 80, valAxisLabelFormatCode: "0\"%\"" }));
  table(s, ["Start year", "Reqs", "App->join", "Offer->join", "Median TTF", "> 45 days"], yearly.map(r => [String(r.start_year) + (r.start_year === 2026 ? " (H1)" : ""), fmt(r.completed_reqs), pct(r.overall_conversion_pct), pct(r.offer_to_join_pct), r.median_time_to_fill_days + " d", pct(r.pct_reqs_over_45_days)]), { x: 8.3, y: 1.45, w: 4.4, colW: [0.95, 0.55, 0.75, 0.8, 0.7, 0.65], fontSize: 10 });
  para(s, bullets([
    `Application-to-join on completed requisitions fell from ${pct(yearly[0].overall_conversion_pct)} (2024) to ${pct(yearly[2].overall_conversion_pct)} (2026 H1), all of it at the offer stage (${pct(yearly[0].offer_to_join_pct)} to ${pct(yearly[2].offer_to_join_pct)}). Earlier stages are flat.`,
    "Median time to fill holds at 38-40 days every quarter; the 45-day breach rate swings between 16% and 26% with no clear direction.",
    "Quarters with weak offer conversion (2024-Q2, 2025-Q2) also had the fewest applications.",
  ], 12), { x: 8.3, y: 3.5, w: 4.4, h: 3.1 });
  source(s, "Q30, Q31. Requisitions started after June 2026 are still open and excluded so quarters are comparable; Q29 has the monthly view of all applications");
}

// 10 Major drop-off
{
  const s = content("Major drop-off stages: application screening and offer-to-join", "Funnel");
  s.addChart(pres.charts.BAR, [{ name: "Drop-off volume", labels: major.map(r => r.transition.replace(" -> next stage", " -> next")), values: major.map(r => r.dropoff_volume) }],
    chartOpts({ x: 0.6, y: 1.35, w: 6.0, h: 4.0, barDir: "col", chartColors: major.map(r => r.classification === "MAJOR" ? HEX.amber : HEX.grey), title: "Applications lost at each transition (total 135,389)", dataLabelFormatCode: "[$-409]#,##0", dataLabelPosition: "outEnd", valAxisHidden: true, valGridLine: { style: "none" }, barGapWidthPct: 60 }));
  table(s, ["Transition", "Drop-off %", "x avg rate", "Share of losses", "Test 1 >=20%", "Test 2 >=1.5x", "Result"], major.map(r => [r.transition.replace(" -> next stage", ""), pct(r.dropoff_pct), r.relative_dropoff_rate.toFixed(2), pct(r.share_of_total_losses_pct), r.test1_share_ge_20pct, r.test2_rate_ge_1_5x_avg, r.classification]),
    { x: 6.9, y: 1.45, w: 5.8, colW: [1.05, 0.8, 0.75, 0.85, 0.8, 0.8, 0.75], fontSize: 10.5 });
  para(s, bullets([
    `Average stage drop-off rate is ${pct(major[0].avg_stage_dropoff_pct, 2)} across the four application transitions; 1.5x that is ${(1.5 * major[0].avg_stage_dropoff_pct).toFixed(1)}%.`,
    `Both the application and offer stages pass both tests. Interview-to-selection (${pct(major[1].dropoff_pct)}, ${pct(major[1].share_of_total_losses_pct)} of losses) passes neither.`,
    `Sensitivity: if the zero-loss selection-to-offer step is left out of the average (${pct(sens[0].avg_excl_zero_step, 2)}), test 2 no longer holds for any stage, but test 1 alone still makes both stages major.`,
  ], 12), { x: 6.9, y: 3.6, w: 5.8, h: 3.0 });
  source(s, "Q32, Q33");
}

// 11 Inside the two major losses
{
  const s = content("Inside the two major losses", "Funnel");
  const app = appLoss.filter(r => r.applications > 1000).map(r => ({ l: (r.outcome === "No Show" ? "No-show" : r.recorded_reason), v: r.applications }));
  s.addChart(pres.charts.BAR, [{ name: "Applications", labels: app.map(a => a.l), values: app.map(a => a.v) }],
    chartOpts({ x: 0.6, y: 1.35, w: 5.9, h: 3.9, barDir: "bar", catAxisOrientation: "maxMin", chartColors: [HEX.navy], title: `Lost before interview (n = ${fmt(F.Application.dropoff_volume)})`, dataLabelFormatCode: "[$-409]#,##0", dataLabelPosition: "outEnd", valAxisHidden: true, valGridLine: { style: "none" } }));
  const off = Q("Q27").filter(r => r.transition === "Offer -> Joining");
  s.addChart(pres.charts.BAR, [{ name: "Offers", labels: off.map(r => r.outcome.replace(" (cancelled requisition)", " - cancelled req")), values: off.map(r => r.applications) }],
    chartOpts({ x: 6.8, y: 1.35, w: 5.9, h: 3.9, barDir: "bar", catAxisOrientation: "maxMin", chartColors: off.map(r => r.outcome.includes("cancelled") ? HEX.grey : HEX.amber), title: `Offers that did not convert (n = ${fmt(F.Offer.dropoff_volume)})`, dataLabelFormatCode: "[$-409]#,##0", dataLabelPosition: "outEnd", valAxisHidden: true, valGridLine: { style: "none" } }));
  para(s, bullets([
    `"Not Scheduled" is a screening rejection, not a scheduling backlog: all ${fmt(notSched)} carry a rejection reason. ${fmt(notSchedFit)} (${pct(100 * notSchedFit / F.Application.dropoff_volume)} of this stage's losses) were rejected for salary, location or eligibility, i.e. people who should have been filtered out before applying. ${fmt(noShow)} were interview no-shows.`,
    `${fmt(cancelled.offers)} of the lost offers (grey) were made on requisitions the client later cancelled.`,
  ], 12), { x: 0.6, y: 5.35, w: 12.1, h: 1.3 });
  source(s, "Q27 (application-stage reasons are recorded in Rejection_Reason)");
}

// 12 Source
pres.addSection({ title: "Segments" });
{
  const s = content("Application sources: every channel converts at 30-33%", "Segments");
  s.addChart(pres.charts.BAR, [
    { name: "All applications", labels: srcRows.map(r => r.application_source), values: srcRows.map(r => r.conversion_pct) },
  ], chartOpts({ x: 0.6, y: 1.35, w: 7.0, h: 5.25, barDir: "bar", catAxisOrientation: "maxMin", chartColors: [HEX.navy], title: "Application-to-join conversion by source", dataLabelFormatCode: "0.0\"%\"", dataLabelPosition: "outEnd", valAxisMinVal: 0, valAxisMaxVal: 40, valAxisHidden: true, valGridLine: { style: "none" }, catAxisLabelFontSize: 10, barGapWidthPct: 35 }));
  const top = srcRows.slice().sort((a, b) => b.applications - a.applications).slice(0, 6);
  table(s, ["Source", "Apps", "Joins", "Conv.", "Join share / app share"], top.map(r => [r.application_source, fmt(r.applications), fmt(r.joins), pct(r.conversion_pct), r.join_share_index.toFixed(2)]), { x: 7.9, y: 1.45, w: 4.8, colW: [1.5, 0.8, 0.75, 0.7, 1.05], fontSize: 10.5 });
  para(s, bullets([
    `The spread is ${pct(srcMin.conversion_pct)} (${srcMin.application_source}) to ${pct(srcMax.conversion_pct)} (${srcMax.application_source}). No source meets the "underperforming" rule (20% below ${pct(overall)}), and every source's share of joins is within 8% of its share of applications.`,
    `On completed requisitions the ranking barely changes (${pct(Math.min(...sourceC.map(r => r.conversion_pct)))} to ${pct(Math.max(...sourceC.map(r => r.conversion_pct)))}). LinkedIn is lowest in both views but holds only 2.7% of volume.`,
    "No source delivers applications while failing to deliver joins. Channel choice should be made on cost per hire, which this dataset does not contain.",
  ], 12), { x: 7.9, y: 3.85, w: 4.8, h: 2.75 });
  source(s, "Q36, Q37. All 18 sources exceed the 30-application minimum; 10 are under 5% of volume");
}

// 13 Recruiter
{
  const s = content("Recruiters: raw gaps disappear once requisition mix is controlled", "Segments");
  const r = recAdj.slice().sort((a, b) => a.observed_to_expected_ratio - b.observed_to_expected_ratio);
  s.addChart(pres.charts.BAR, [{ name: "Observed / expected", labels: r.map(x => `${x.recruiter} (raw ${x.raw_conversion_all_reqs_pct.toFixed(0)}%)`), values: r.map(x => x.observed_to_expected_ratio) }],
    chartOpts({ x: 0.6, y: 1.35, w: 7.6, h: 5.25, barDir: "bar", catAxisOrientation: "maxMin", chartColors: r.map(x => x.observed_to_expected_ratio < 0.95 ? HEX.amber : HEX.navy), title: "Mix-adjusted conversion: observed / expected (1.00 = as expected; underperforming <= 0.80)", dataLabelFormatCode: "0.00", dataLabelPosition: "outEnd", dataLabelFontSize: 9, valAxisMinVal: 0, valAxisMaxVal: 1.2, valAxisHidden: true, valGridLine: { style: "none" }, catAxisLabelFontSize: 9, barGapWidthPct: 30 }));
  para(s, bullets([
    `Raw conversion ranges from ${pct(rawMin.raw_conversion_all_reqs_pct)} (${rawMin.recruiter}) to ${pct(rawMax.raw_conversion_all_reqs_pct)} (${rawMax.recruiter}); five recruiters look "underperforming" on that basis.`,
    (() => { const low5 = recRaw.slice(0, 5).map(x => recMix.find(m => m.recruiter === x.recruiter)); const sh = low5.map(m => m.pct_apps_on_cancelled_reqs + m.pct_apps_on_open_reqs); return `Their requisitions explain it: those five have ${Math.round(Math.min(...sh))}-${Math.round(Math.max(...sh))}% of their applications on cancelled or still-open requisitions (${rawMin.recruiter}: ${pct(recMix.find(m => m.recruiter === rawMin.recruiter).pct_apps_on_cancelled_reqs, 0)} on cancelled ones). Comparing`; })() + " each recruiter with other recruiters on the same department, priority, size band and status, the observed-to-expected ratio runs " + adjMin.toFixed(2) + " to " + adjMax.toFixed(2) + ". None is 20% below expected.",
    "Two sit 9-10% below expected (Yash Rawat 0.90, Jyoti Bose 0.91): worth watching, not acting on. Time to fill is within 3 days of the size-band median for every recruiter.",
  ], 12), { x: 8.5, y: 1.4, w: 4.2, h: 5.2 });
  source(s, "Q38-Q42. Adjustment uses completed requisitions and a leave-own-recruiter-out benchmark per cell");
}

// 14 Department and role
{
  const s = content("Departments and roles: none underperform after mix control", "Segments");
  const d = dept.slice().sort((a, b) => a.conversion_completed_reqs_pct - b.conversion_completed_reqs_pct);
  s.addChart(pres.charts.BAR, [
    { name: "All applications", labels: d.map(x => x.department), values: d.map(x => x.conversion_pct) },
    { name: "Completed requisitions", labels: d.map(x => x.department), values: d.map(x => x.conversion_completed_reqs_pct) },
  ], chartOpts({ x: 0.6, y: 1.35, w: 6.6, h: 5.25, barDir: "bar", catAxisOrientation: "maxMin", chartColors: [HEX.grey, HEX.navy], title: "Application-to-join conversion % by department", dataLabelFormatCode: "0.0", dataLabelFontSize: 9, showLegend: true, legendPos: "b", valAxisMinVal: 0, valAxisMaxVal: 50, valAxisHidden: true, valGridLine: { style: "none" }, barGapWidthPct: 35 }));
  table(s, ["Department", "Median TTF", "> 45 d", "Completed reqs"], dept.slice().sort((a, b) => b.median_req_ttf_days - a.median_req_ttf_days).map(r => [r.department, r.median_req_ttf_days + " d", pct(r.pct_reqs_over_45_days), String(r.completed_reqs_with_join) + (r.completed_reqs_with_join < 30 ? "*" : "")]), { x: 7.5, y: 1.45, w: 5.2, colW: [1.9, 1.1, 0.9, 1.3], fontSize: 10 });
  para(s, bullets([
    "No department is underperforming (all above 25.9% raw; 31-41% on completed reqs) and none is slow (all 35-40 days vs the 48.8-day slow line).",
    "High-volume departments (Household Services, Supply Chain) convert best: larger requisitions keep offering until filled.",
    "Roles: Data Entry Operator (28.9%) and Operations Executive (29.2%) fall just under the 30.1% line on completed reqs; each is under 1% of volume, so treat as low confidence. *Administration: fewer than 30 completed reqs.",
  ], 11), { x: 7.5, y: 4.6, w: 5.2, h: 2.05 });
  source(s, "Q43, Q44, Q46, Q47");
}

// 15 Location
{
  const s = content("Locations: weak cities reflect cancelled and open requisitions", "Segments");
  const l = loc.slice().sort((a, b) => a.conversion_pct - b.conversion_pct);
  s.addChart(pres.charts.BAR, [
    { name: "All applications", labels: l.map(x => x.location), values: l.map(x => x.conversion_pct) },
    { name: "Completed requisitions", labels: l.map(x => x.location), values: l.map(x => x.conversion_completed_reqs_pct) },
  ], chartOpts({ x: 0.6, y: 1.35, w: 12.1, h: 3.7, barDir: "col", chartColors: [HEX.grey, HEX.navy], title: "Application-to-join conversion % by job location (27 cities, 4,909-11,194 applications each)", showValue: false, showLegend: true, legendPos: "t", valAxisMinVal: 0, valAxisMaxVal: 50, valAxisLabelFormatCode: "0\"%\"", catAxisLabelFontSize: 9, catAxisLabelRotate: -45, barGapWidthPct: 40 }));
  const w = l.slice(0, 3);
  para(s, bullets([
    `${w.map(x => `${x.location} ${pct(x.conversion_pct)}`).join(", ")} fall below the 25.9% line on all applications. On completed requisitions they convert at ${w.map(x => pct(x.conversion_completed_reqs_pct)).join(", ")}, in line with the ${pct(completedOverall.conversion_pct)} completed baseline. ${w[0].location} had ${pct(w[0].pct_apps_on_cancelled_reqs, 0)} of its applications on requisitions that were later cancelled (Guwahati ${pct(w[1].pct_apps_on_cancelled_reqs, 0)}, Surat ${pct(w[2].pct_apps_on_cancelled_reqs, 0)}).`,
    "Kolkata, Noida, Bhubaneswar, Bangalore and Pune sit 20%+ above the raw baseline. No city is slow (median time to fill 35-41 days).",
  ], 12), { x: 0.6, y: 5.25, w: 12.1, h: 1.4 });
  source(s, "Q45 (location = requisition job location, conversion and cancelled-requisition share per city)");
}

// 16 Speed
pres.addSection({ title: "Speed" });
{
  const s = content("Where the time goes: waiting for applicants, not processing them", "Speed");
  const lab = ["Req start -> application", "Application -> interview", "Interview -> offer", "Offer -> joining"];
  const val = [joinedStages.median_req_to_application, joinedStages.median_app_to_interview, joinedStages.median_interview_to_offer, joinedStages.median_offer_to_join];
  s.addChart(pres.charts.BAR, [{ name: "Median days", labels: lab, values: val }],
    chartOpts({ x: 0.6, y: 1.35, w: 6.4, h: 3.6, barDir: "bar", catAxisOrientation: "maxMin", chartColors: [HEX.amber, HEX.navy, HEX.navy, HEX.navy], title: `Median days per stage, joined candidates (n = ${fmt(joinedStages.joined_journeys)})`, dataLabelFormatCode: "0\" days\"", dataLabelPosition: "outEnd", valAxisHidden: true, valGridLine: { style: "none" } }));
  table(s, ["Interval", "Population", "n", "P25", "Median", "P75"], stageMed.map(r => [r.interval_name.replace(" (scheduling delay)", "").replace(" (hire-level time to fill)", " (each hire)").replace(" (requisition time to fill)", ""), r.population, fmt(r.records), r.p25_days, r.median_days, r.p75_days]), { x: 7.2, y: 1.45, w: 5.5, colW: [2.0, 1.3, 0.7, 0.45, 0.6, 0.45], fontSize: 9.5 });
  para(s, bullets([
    `A joined candidate spends a median ${joinedStages.median_app_to_interview} days to interview, ${joinedStages.median_interview_to_offer} to offer and ${joinedStages.median_offer_to_join} to joining: about 17 days of process. The longest wait is before the application arrives (median ${joinedStages.median_req_to_application}, mean ${joinedStages.mean_req_to_application} days).`,
    "A requisition's first hire joins at a median 11 days; the last at 39. Delay is concentrated in building enough pipeline to fill the last positions, not spread across the process.",
    "Interview rounds (1-3) do not change timing (Q50). Verification and training have no dates, so their duration cannot be measured.",
  ], 12), { x: 0.6, y: 5.05, w: 12.1, h: 1.6 });
  source(s, "Q48-Q50");
}

// 17 Ageing
{
  const s = content("Requisition ageing against the 45-day target", "Speed");
  const buckets = [...new Set(ageing.map(r => r.age_bucket))];
  const get = (p, b) => (ageing.find(r => r.population.startsWith(p) && r.age_bucket === b) || { requisitions: 0 }).requisitions;
  s.addChart(pres.charts.BAR, [
    { name: "Completed (time to fill)", labels: buckets.map(b => b.slice(3)), values: buckets.map(b => get("Completed", b)) },
    { name: "Open (age at 31 Dec 2026)", labels: buckets.map(b => b.slice(3)), values: buckets.map(b => get("Open", b)) },
  ], chartOpts({ x: 0.6, y: 1.35, w: 6.2, h: 4.0, barDir: "col", chartColors: [HEX.navy, HEX.amber], title: "Requisitions by days elapsed (1,389 completed, 267 open)", dataLabelFormatCode: "[$-409]#,##0", dataLabelPosition: "outEnd", showLegend: true, legendPos: "b", valAxisHidden: true, valGridLine: { style: "none" } }));
  s.addChart(pres.charts.BAR, [{ name: "% over 45 days", labels: sizeBreach.map(r => r.size_band.slice(3) + ` (n=${r.completed_reqs})`), values: sizeBreach.map(r => r.pct_over_45) }],
    chartOpts({ x: 7.1, y: 1.35, w: 5.6, h: 4.0, barDir: "col", chartColors: [HEX.amber], title: "% of completed requisitions over 45 days, by size", dataLabelFormatCode: "0.0\"%\"", dataLabelPosition: "outEnd", valAxisMinVal: 0, valAxisMaxVal: 110, valAxisHidden: true, valGridLine: { style: "none" }, catAxisLabelFontSize: 10 }));
  para(s, bullets([
    `994 of 1,389 completed requisitions closed in 31-45 days and 253 in 46-60: many breaches are near-misses. The ${fmt(dd2L1.reqs_over_45)} late requisitions hold ${pct(dd2L1.pct_positions_in_late_reqs)} of all positions.`,
    `${fmt(openOver45)} of 267 open requisitions are already past 45 days and 161 past 90; these need an ageing review, not more sourcing.`,
  ], 12), { x: 0.6, y: 5.5, w: 12.1, h: 1.15 });
  source(s, "Q51, Q59, Q60. The data's last date (31 Dec 2026) is used as the age reference for open requisitions");
}

// 18 Deep dive 1
pres.addSection({ title: "Deep dives" });
{
  const s = content("Deep dive 1: why 41% of offers never become joins", "Deep dives");
  const live = dd1L1.find(r => r.req_group.startsWith("Live")), canc = dd1L1.find(r => r.req_group.startsWith("Cancelled"));
  const lv = [
    ["Level 1  Offer outcome", `${fmt(live.offers + canc.offers)} offers. ${fmt(canc.offers)} were on cancelled requisitions (0 joins). On live requisitions ${pct(live.offer_to_join_pct)} join; median ${live.median_offer_to_join_days} days to join.`],
    ["Level 2  Salary gap", `Completed reqs (${fmt(offersCompleted.offers)} offers): >5% below expectation ${pct(salaryLow.offer_to_join_pct)} join; within +/-5% ~67%; 5%+ above ${pct(salaryHigh.offer_to_join_pct)}.`],
    ["Level 3  Verification", `Cleared (BGV Pass + documents complete): ${pct(cleared.offer_to_join_pct)} join. Not cleared: 0 of ${fmt(notCleared.offers)}. The salary effect shrinks inside the cleared group (89.9% vs 99.7%).`],
    ["Level 4  What blocks", `Not-cleared offers are ${pct(notClearedShare)} of lost offers. Pending checks: 10,353; BGV fails: 5,631. Only ${fmt(cleared.lost_offers)} cleared candidates were lost.`],
  ];
  lv.forEach((t, i) => card(s, 0.6, 1.35 + i * 1.3, 5.6, 1.18, t[0], t[1], { size: 11.5 }));
  const bands = dd1L3.filter(r => r.salary_gap_band !== null);
  const labs = [...new Set(bands.map(r => r.salary_gap_band))];
  const val = g => labs.map(b => (bands.find(r => r.salary_gap_band === b && r.verification_group.startsWith(g)) || {}).offer_to_join_pct);
  s.addChart(pres.charts.BAR, [
    { name: "Verification cleared", labels: labs.map(b => b.slice(3).replace(" expectation", "")), values: val("BGV") },
    { name: "Not cleared", labels: labs.map(b => b.slice(3).replace(" expectation", "")), values: val("Not") },
    { name: "All offers", labels: labs.map(b => b.slice(3).replace(" expectation", "")), values: dd1L2.map(r => r.offer_to_join_pct) },
  ], chartOpts({ x: 6.5, y: 1.35, w: 6.2, h: 3.9, barDir: "col", chartColors: [HEX.navy, HEX.grey, HEX.amber], title: "Offer-to-join % by salary gap (completed reqs, n = 79,159)", dataLabelFormatCode: "0", dataLabelFontSize: 9, showLegend: true, legendPos: "b", valAxisMinVal: 0, valAxisMaxVal: 110, valAxisHidden: true, valGridLine: { style: "none" }, catAxisLabelFontSize: 10 }));
  para(s, [{ text: "Reading: verification status is the stronger factor. Salary still matters among cleared candidates, and offers below expectation are also less likely to clear (61.6% vs 98.0%), so part of the salary effect may be candidates disengaging and leaving verification incomplete. The data cannot show which comes first.", options: { fontSize: 11.5 } }], { x: 6.5, y: 5.35, w: 6.2, h: 1.3 });
  source(s, "Q54-Q58");
}

// 19 Deep dive 2
{
  const s = content("Deep dive 2: why requisitions miss the 45-day target", "Deep dives");
  const sm = dd2L4.filter(r => r.size_group === "<=50 positions");
  const on = sm.find(r => r.req_group.startsWith("Within")), late = sm.find(r => r.req_group.startsWith("Over"));
  const pr = dd2L3.filter(r => r.factor === "Priority");
  const lv = [
    ["Level 1  45-day performance", `${fmt(dd2L1.reqs_over_45)} of ${fmt(dd2L1.completed_reqs_with_join)} completed reqs (${pct(dd2L1.pct_over_45)}) breach; median ${dd2L1.median_ttf_days} days, ${dd2L1.median_ttf_late_reqs} for late ones. They hold ${pct(dd2L1.pct_positions_in_late_reqs)} of positions.`],
    ["Level 2  Requisition size", `Breach rate rises with headcount: ${sizeBreach.map(r => pct(r.pct_over_45, 0)).join(" / ")} for 1-20 / 21-50 / 51-200 / 200+ positions. Plans ignore this: median ${planAll.median_planned_days} days planned; ${pct(planAll.pct_missing_own_plan)} miss it.`],
    ["Level 3  Small reqs (<=50)", `Priority does not explain the rest: ${pr.map(r => `${r.value} ${pct(r.pct_over_45, 0)}`).join(", ")}. Department ranges ${pct(Math.min(...dd2L3.filter(r => r.factor === "Department").map(r => r.pct_over_45)), 0)}-${pct(Math.max(...dd2L3.filter(r => r.factor === "Department").map(r => r.pct_over_45)), 0)} with no outlier.`],
    ["Level 4  Stage decomposition", `For late small reqs the last hire's application arrived on day ${late.med_start_to_last_hire_application} vs ${on.med_start_to_last_hire_application} for on-time ones. Interview (+${late.med_app_to_interview - on.med_app_to_interview}) and offer-to-join (+${late.med_offer_to_join - on.med_offer_to_join}) add a day each.`],
  ];
  lv.forEach((t, i) => card(s, 0.6, 1.35 + i * 1.3, 5.6, 1.18, t[0], t[1], { size: 11.5 }));
  const cats = ["Start -> last hire applied", "Application -> interview", "Interview -> offer", "Offer -> join"];
  s.addChart(pres.charts.BAR, [
    { name: `Within 45 days (n=${on.completed_reqs})`, labels: cats, values: [on.med_start_to_last_hire_application, on.med_app_to_interview, on.med_interview_to_offer, on.med_offer_to_join] },
    { name: `Over 45 days (n=${late.completed_reqs})`, labels: cats, values: [late.med_start_to_last_hire_application, late.med_app_to_interview, late.med_interview_to_offer, late.med_offer_to_join] },
  ], chartOpts({ x: 6.5, y: 1.35, w: 6.2, h: 3.9, barDir: "bar", catAxisOrientation: "maxMin", chartColors: [HEX.navy, HEX.amber], title: "Median days in the last hire's journey, reqs <=50 positions", dataLabelFormatCode: "0", dataLabelPosition: "outEnd", showLegend: true, legendPos: "b", valAxisHidden: true, valGridLine: { style: "none" } }));
  const p200 = pace.find(r => r.size_band.startsWith("4"));
  para(s, [{ text: `Reading: late requisitions are late because the final applicant arrives late. Processing speed is the same. At the observed pace (${p200.median_joins_per_week.toFixed(0)} joins a week), a 200+ position requisition needs about ${p200.median_weeks_needed_at_that_pace.toFixed(0)} weeks; the 45-day target is unreachable for it by design.`, options: { fontSize: 11.5 } }], { x: 6.5, y: 5.35, w: 6.2, h: 1.3 });
  source(s, "Q52, Q53, Q59-Q63");
}

// 20 Root causes
pres.addSection({ title: "Findings and actions" });
{
  const s = content("Root causes and what they mean for the business", "Findings and actions");
  const rc = [
    ["Weak pre-application filtering", `${fmt(notSchedFit)} applications were rejected before interview for salary, location or eligibility. Recruiters spend screening effort on people the job posting could have filtered out.`],
    ["Verification as a late, hard gate", `${fmt(notCleared.offers)} offers on completed requisitions were made before verification cleared and none of them joined. Offers are effectively released before the candidate is confirmed.`],
    ["Offers below candidate expectation", `${pct(100 * salaryLow.offers / offersCompleted.offers)} of offers are more than 5% below what the candidate asked for; they join at ${pct(salaryLow.offer_to_join_pct)}.`],
    ["Work on requisitions that die", `${fmt(cancelled.applications)} applications and ${fmt(cancelled.offers)} offers went to 144 requisitions the client cancelled; there is no cancellation date to show when work should have stopped.`],
    ["Targets that ignore volume", "A single 45-day target and a 19-day planned close are applied to requisitions of 5 and 2,000 positions alike, so large requisitions breach by construction."],
    ["Not a recruiter or channel issue", "Raw recruiter and location gaps disappear once requisition mix is controlled, and sources differ by 3 points. Managing these would not move the headline."],
  ];
  rc.forEach((t, i) => card(s, 0.6 + (i % 3) * 4.1, 1.4 + Math.floor(i / 3) * 2.65, 3.9, 2.45, t[0], t[1], { size: 12.5, fill: i === 5 ? "E9ECF0" : HEX.pale }));
  source(s, "Q27, Q36, Q41, Q45, Q53-Q57, Q21");
}

// 21 Prioritisation matrix (plotted from Q64)
{
  const s = content("Prioritisation: loss volume against Zentro's control of the cause", "Findings and actions");
  const X0 = 0.9, Y0 = 1.45, W = 7.2, H = 4.9;
  s.addShape(pres.shapes.RECTANGLE, { x: X0, y: Y0, w: W, h: H, fill: { color: "FFFFFF" }, line: { color: "C9D1DA", width: 1 } });
  const SPLIT = 0.65; // between "Medium" (0.55) and "Medium-High" (0.75): the controllability cut used by the Q64 priority rule
  s.addShape(pres.shapes.RECTANGLE, { x: X0 + W * SPLIT, y: Y0, w: W * (1 - SPLIT), h: H / 2, fill: { color: "FBEFE4" }, line: { color: "C9D1DA", width: 1 } });
  s.addShape(pres.shapes.LINE, { x: X0 + W * SPLIT, y: Y0, w: 0, h: H, line: { color: "C9D1DA", width: 1, dashType: "dash" } });
  s.addShape(pres.shapes.LINE, { x: X0, y: Y0 + H / 2, w: W, h: 0, line: { color: "C9D1DA", width: 1, dashType: "dash" } });
  s.addText("Act now (>=20k, controllable)", { x: X0 + W - 3.1, y: Y0 + 0.08, w: 3.0, h: 0.3, fontSize: 11, bold: true, color: HEX.amber, align: "right", margin: 0, isTextBox: true });
  s.addText("Controllability by Zentro  ->", { x: X0, y: Y0 + H + 0.05, w: W, h: 0.3, fontSize: 11, color: HEX.sub, align: "center", margin: 0, isTextBox: true });
  s.addText("Loss volume  ->", { x: 0.1, y: Y0 + H / 2 - 0.15, w: 1.4, h: 0.3, fontSize: 11, color: HEX.sub, rotate: 270, align: "center", margin: 0, isTextBox: true });
  const ctrl = { "High": 0.88, "Medium-High": 0.75, "Medium": 0.55, "Low-Medium": 0.35, "Low": 0.15 };
  const items = prio.filter(r => r.loss_volume !== null);
  const vmax = 40000; // midline = 20,000, the 'high volume' threshold in Q64; larger values are drawn at the top edge
  const jitter = { F3: -0.04, F4: 0.04, F6: 0, F5: 0.02, F7: -0.02, F1: 0, F2: 0 };
  items.forEach(r => {
    const cx = X0 + W * (ctrl[r.controllability] + (jitter[r.id] || 0));
    const cy = Math.max(Y0 + 0.8, Y0 + H * (1 - Math.min(r.loss_volume, vmax) / vmax));
    const d = 0.25 + 0.5 * Math.min(r.loss_rate_pct, 50) / 50;
    const isP1 = r.priority.startsWith("Priority 1");
    s.addShape(pres.shapes.OVAL, { x: cx - d / 2, y: cy - d / 2, w: d, h: d, fill: { color: isP1 ? HEX.amber : HEX.navy, transparency: 15 }, line: { color: "FFFFFF", width: 1.5 } });
    s.addText(r.id, { x: cx + d / 2 + 0.04, y: cy - 0.16, w: 0.5, h: 0.32, fontSize: 11, bold: true, color: HEX.ink, margin: 0, isTextBox: true });
  });
  table(s, ["ID", "Finding", "Volume", "Rate", "Priority"], prio.map(r => [r.id, r.finding, r.loss_volume === null ? "n/a" : fmt(r.loss_volume), r.loss_rate_pct === null ? "n/a" : pct(r.loss_rate_pct), r.priority.replace(" - no action on current evidence", "")]), { x: 8.4, y: 1.45, w: 4.3, colW: [0.35, 1.9, 0.65, 0.55, 0.85], fontSize: 8.5 });
  s.addText("Bubble size = loss rate; volume axis capped at 40k (F1 = 55k). F7 volume is positions in late requisitions; F8 and F9 have no loss volume (mix effects / small gaps).", { x: 8.4, y: 6.05, w: 4.3, h: 0.55, fontSize: 10, color: HEX.sub, margin: 0, isTextBox: true });
  source(s, "Q64. Controllability is the analyst's judgement, stated per finding in the workbook (sheet 39)");
}

// 22 Recommendations
{
  const s = content("Recommendations and the KPI each should move", "Findings and actions");
  table(s, ["#", "Problem and evidence", "Action", "Owner", "KPI (baseline)", "Measure over"], [
    ["1", `${fmt(notCleared.offers)} offers lost with verification not cleared (${pct(notClearedShare, 0)} of offer losses)`, "Collect documents and start BGV at selection; release offer on clearance or with a 7-day tracked deadline; chase 'Pending' daily", "TA operations + BGV vendor", `Verification clearance ${pct(100 * cleared.offers / offersCompleted.offers)}; offer-to-join ${pct(offerC.conversion_pct)}`, "2 quarters"],
    ["2", `${fmt(notSchedFit)} screen-outs for salary, location, eligibility`, "Show pay range, location and eligibility in every posting; add 3 knock-out questions to the application", "Sourcing / employer brand", `App-to-interview ${pct(F.Application.conversion_pct)}; fit screen-outs`, "1 quarter"],
    ["3", `Offers >5% below expectation join at ${pct(salaryLow.offer_to_join_pct)}`, "Capture expectation at screening; agree a floor with clients; flag any offer >5% below for approval", "TA + client account managers", `Share of offers >5% below: ${pct(100 * salaryLow.offers / offersCompleted.offers)}`, "2 quarters"],
    ["4", `${fmt(cancelled.offers)} offers on cancelled reqs`, "Weekly requisition health check with clients; freeze offers when a client signals a hold; record cancellation date", "Account management", "Offers on cancelled reqs (10,222 over 3 yrs)", "Ongoing"],
    ["5", `${pct(dd2L1.pct_over_45)} of reqs >45 days; plan 19 d vs actual 39 d`, "Set target by size band; split 50+ position reqs into hiring waves; escalate open reqs at day 30 and review the 242 aged >45", "TA leadership", `Reqs >45 days ${pct(dd2L1.pct_over_45)}; positions in late reqs ${pct(dd2L1.pct_positions_in_late_reqs)}`, "2 quarters"],
    ["6", `${fmt(noShow)} interview no-shows (8.3%)`, "Confirmation call/WhatsApp 24 h before interview; offer walk-in slots", "Telecalling team", "No-show rate 8.3%", "1 quarter"],
  ], { x: 0.6, y: 1.35, w: 12.1, colW: [0.35, 2.75, 3.75, 1.65, 2.4, 1.2], fontSize: 10 });
  para(s, [{ text: "Improvement targets are scenarios to be agreed, not forecasts. For example, if half of the not-cleared offers on completed requisitions had cleared and joined at the cleared rate (94%), offer-to-join would rise from 68.8% to about 81%. Recruiter and channel changes are not recommended on this evidence; recruiter reporting should use mix-adjusted figures.", options: { fontSize: 11.5 } }], { x: 0.6, y: 5.75, w: 12.1, h: 0.9 });
  source(s, "Q25, Q26, Q27, Q53-Q57, Q59, Q64");
}

// 23 Leadership questions
{
  const s = content("Answers to the leadership questions", "Findings and actions");
  const qa = [
    ["Is delay spread across the process or concentrated?", `Concentrated. Interview to offer takes a median ${joinedStages.median_interview_to_offer} days and application to interview ${joinedStages.median_app_to_interview}. Time goes on waiting for enough applicants to fill the last positions (first hire day 11, last day 39) and on offer to joining (${joinedStages.median_offer_to_join} days).`],
    ["Which sources deliver applications but fail to deliver joins?", `None. Join share matches application share for all 18 sources (index 0.93-1.02); conversion spans only ${pct(srcMin.conversion_pct)}-${pct(srcMax.conversion_pct)}.`],
    ["Do recruiter differences remain after role and location?", `No. Adjusted for department, priority, size and status, every recruiter is within 10% of expected (${adjMin.toFixed(2)}-${adjMax.toFixed(2)}).`],
    ["Does the salary gap explain offer drop-offs?", `Partly. Join rate rises from ${pct(salaryLow.offer_to_join_pct)} to ${pct(salaryHigh.offer_to_join_pct)} across the gap bands, but verification status explains more (94% vs 0%), and the two are linked.`],
    ["Do verification and training add time without changing outcomes?", "Time: cannot be measured (no dates). Outcomes: verification changes them completely; training cannot be assessed because only joiners have Training_Completed = Yes."],
  ];
  qa.forEach((t, i) => {
    s.addText(t[0], { x: 0.6, y: 1.35 + i * 1.07, w: 4.2, h: 0.95, fontSize: 13, bold: true, color: HEX.navy, valign: "top", margin: 0, isTextBox: true });
    s.addText(t[1], { x: 5.0, y: 1.35 + i * 1.07, w: 7.7, h: 0.95, fontSize: 12.5, color: HEX.ink, valign: "top", margin: 0, isTextBox: true });
  });
  source(s, "Q36, Q41, Q48-Q49, Q55-Q57");
}

// 24 Limitations
{
  const s = content("Data limitations and questions the current dataset cannot answer", "Findings and actions");
  table(s, ["Question", "Why it cannot be answered", "Data needed", "What it would add"], [
    ["How long do verification and training take?", "No start/end dates for BGV, documents or training", "BGV initiated / completed dates; training dates", "Measure the offer-to-join gap by step"],
    ["When and how often do candidates accept offers?", "No acceptance flag or date; selection date = offer date", "Offer accepted Y/N + date; selection date", "Separate decline from post-acceptance drop-out"],
    ["Does training change joining outcomes?", "Training_Completed = Yes for all 64,966 joiners and no one else", "Training status for non-joiners", "Test training as a cause, not a by-product"],
    ["How many unique people apply?", "Candidate_ID is unique per application; only a phone match exists", "Persistent person ID", "Repeat-applicant and re-hire analysis"],
    ["When should work on a cancelled requisition stop?", "No cancellation date or reason timestamp", "Cancellation / hold dates", "Quantify avoidable effort"],
    ["Which channel is most efficient?", "No cost per source", "Spend per channel and month", "Cost per hire by source"],
    ["Is recruiter workload a factor?", "No capacity or concurrent-load data", "Active reqs per recruiter per week", "Fair productivity comparison"],
  ], { x: 0.6, y: 1.35, w: 12.1, colW: [2.9, 3.4, 2.9, 2.9], fontSize: 10.5 });
  para(s, [{ text: `Also note: ${fmt(dq["Dates later than the analysis date (2026-12-04)"])} records are dated after 4 Dec 2026 (the data runs to 31 Dec 2026); rejection reasons are spread almost evenly across categories, which limits what they reveal; recent requisitions are right-censored, so trends use completed requisitions only.`, options: { fontSize: 11.5 } }], { x: 0.6, y: 5.6, w: 12.1, h: 1.0 });
  source(s, "Q06, Q07, Q18");
}

// 25 Conclusion
{
  const s = pres.addSlide({ masterName: "COVER", sectionTitle: "Findings and actions" }); slideNo++;
  s.addText("Management conclusion", { x: 0.8, y: 0.7, w: 11.5, h: 0.8, fontFace: "Cambria", fontSize: 34, bold: true, color: "FFFFFF", margin: 0, isTextBox: true });
  s.addText(bullets([
    `Zentro turns ${pct(overall)} of applications into hires (${pct(completedOverall.conversion_pct)} on requisitions that ran their course). Interviews and offers are processed quickly and are not the problem.`,
    `The losses that Zentro controls sit at two points: applications that should never have been accepted for screening, and offers released before verification cleared. Together they account for ${fmt(notSchedFit + notCleared.offers)} lost applications and offers.`,
    "The 45-day target is missed mainly by large requisitions planned on timelines they cannot meet. Size-based targets and wave hiring fix the metric and the expectation.",
    "Recruiters and channels perform alike once requisition mix is controlled, so effort should go to process, not people or channel reallocation.",
    `Next step: run recommendations 1 and 2 as a two-quarter pilot in Supply Chain and Logistics (${pct(sumBy(dept.filter(d => ["Supply Chain", "Logistics"].includes(d.department)), d => d.share_of_applications_pct), 0)} of applications) and track the KPIs listed against this baseline.`,
  ], 18).map(x => Object.assign(x, { options: Object.assign(x.options, { color: "FFFFFF", paraSpaceAfter: 14 }) })), { x: 0.8, y: 1.75, w: 11.7, h: 5.2, margin: 0, valign: "top", isTextBox: true });
}

(async () => {
  fs.mkdirSync(OUTDIR, { recursive: true });
  await pres.writeFile({ fileName: OUTFILE });
  const theme = process.env.APPLY_THEME_JS;
  if (theme) { const { applyTheme } = require(theme); await applyTheme(OUTFILE, THEME); }
  console.log("wrote", OUTFILE, "slides:", slideNo);
})();
