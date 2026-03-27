/* ======================================================================== */
/* TASK C: OVERALL SURVIVAL (OS) REPORT                                     */
/* ======================================================================== */

/* 0. Clean the WORK library to prevent any residual variable type conflicts */
proc datasets lib=work kill nolist; quit;

options nodate nonumber validvarname=v7 nofmterr missing=' ';

/* Set your libraries */
libname in  "/home/u64345048/RWD/Analysis"; 
libname out "/home/u64345048/RWD/output";
proc printto log="/home/u64345048/RWD/output/Overall_Summary.log" new;
run;

/* ========================================================= */
/* 1. Calculate Event Counts                                 */
/* ========================================================= */
proc sql;
    create table counts as
    select cohortN,
           count(*) as N,
           sum(case when CNSR=0 then 1 else 0 end) as events,
           sum(case when CNSR=1 then 1 else 0 end) as censored
    from in.os
    group by cohortN;
quit;

/* Format the N (%) strings */
data fmt_counts;
    set counts;
    length row1 row2 row3 $50;
    row1 = strip(put(N, 8.0));
    row2 = strip(put(events, 8.0)) || " (" || strip(put((events/N)*100, 8.1)) || "%)";
    row3 = strip(put(censored, 8.0)) || " (" || strip(put((censored/N)*100, 8.1)) || "%)";
run;

/* ========================================================= */
/* 2. Calculate Kaplan-Meier Survival Estimates              */
/* ========================================================= */
/* Suppress console output so it doesn't clutter the PDF */
ods select none; 
ods output Quartiles=km_quartiles;
proc lifetest data=in.os;
    time AVAL * CNSR(1); /* CNSR=1 means censored (no event) */
    strata cohortN;
run;
ods select all;

/* Process the Quartiles output to extract Median, CIs, and IQR */
proc sort data=km_quartiles; by cohortN Percent; run;

data fmt_km;
    length median_str $50 ci_str $50 p25 $20 p75 $20 iqr_str $50;
    retain median_str ci_str p25 p75;
    set km_quartiles;
    by cohortN;

    /* Initialize strings as "NR" (Not Reached) for cohorts with too few events */
    if first.cohortN then do;
        median_str = "NR"; ci_str = "(NR, NR)"; p25 = "NR"; p75 = "NR";
    end;

    /* Percent = 50 is the Median */
    if Percent = 50 then do;
        if not missing(Estimate) then median_str = strip(put(Estimate, 8.2));
        
        if not missing(LowerLimit) and not missing(UpperLimit) then
            ci_str = "(" || strip(put(LowerLimit, 8.2)) || ", " || strip(put(UpperLimit, 8.2)) || ")";
        else if not missing(LowerLimit) then
            ci_str = "(" || strip(put(LowerLimit, 8.2)) || ", NR)";
    end;

    /* Extract 25th and 75th percentiles */
    if Percent = 25 then do;
        if not missing(Estimate) then p25 = strip(put(Estimate, 8.2));
    end;
    if Percent = 75 then do;
        if not missing(Estimate) then p75 = strip(put(Estimate, 8.2));
    end;

    /* Output one compiled row per cohort */
    if last.cohortN then do;
        iqr_str = strip(p25) || " - " || strip(p75);
        output;
    end;

    keep cohortN median_str ci_str iqr_str;
run;

/* ========================================================= */
/* 3. Combine and Transpose into Mock Shell Structure        */
/* ========================================================= */
data combined;
    merge fmt_counts(in=a) fmt_km;
    by cohortN;
    if a;
    
    /* Fallback if a cohort had 0 events and generated no KM stats */
    if missing(median_str) then do;
        median_str = "NR"; ci_str = "(NR, NR)"; iqr_str = "NR - NR";
    end;
run;

/* Map rows exactly to the document shell layout */
data struct;
    set combined;
    length label $100 col_val $50 ord 8;

    ord=1; label="No. of Subjects"; col_val=row1; output;
    ord=2; label="No. of Subjects with Event, n (%)"; col_val=row2; output;
    ord=3; label="No. of Subjects without Event, n (%)"; col_val=row3; output;
    ord=4; label="Median"; col_val=median_str; output;
    ord=5; label="(95% CI)"; col_val=ci_str; output;
    ord=6; label="25th-75th Percentile"; col_val=iqr_str; output;
run;

proc sort data=struct; by ord label; run;

/* Transpose rows into Columns */
proc transpose data=struct out=report_data(drop=_name_);
    by ord label;
    id cohortN;
    var col_val;
run;

data final_report;
    length label $100 NOAC Warfarin Aspirin $50;
    set report_data;
    
    /* Map transposed numeric columns (1=NOAC, 2=Warfarin, 3=Aspirin) */
    NOAC = _1;
    Warfarin = _2;
    Aspirin = _3;
    
    /* Clean missing strings securely */
    if NOAC = "" then NOAC = "0";
    if Warfarin = "" then Warfarin = "0";
    if Aspirin = "" then Aspirin = "0";
run;

/* ========================================================= */
/* 4. Print Exact Format to PDF and RTF                      */
/* ========================================================= */
ods rtf file="/home/u64345048/RWD/output/Overall_Survival.rtf";
title1 "Overall Survival Summary";
title2 "AF Patient who are treated with Aspirin, Warfarin or NOAC";

proc report data=final_report nowd split='|' style(header)=[font_weight=bold textalign=center];
    /* Arrange exactly as requested: NOAC -> WARFARIN -> ASPIRIN */
    columns ord label NOAC Warfarin Aspirin;

    define ord / order order=internal noprint;
    define label / display " " style(column)=[width=3.5in textalign=left];
    define NOAC / display "NOAC|(n=194)" style(column)=[width=1.5in textalign=center];
    define Warfarin / display "WARFARIN|(n=28)" style(column)=[width=1.5in textalign=center];
    define Aspirin / display "ASPIRIN|(n=60)" style(column)=[width=1.5in textalign=center];
run;

ods pdf close;
ods rtf close;
title1;
title2;
proc printto; run;