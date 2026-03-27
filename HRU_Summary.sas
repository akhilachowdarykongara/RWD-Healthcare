/* ======================================================================== */
/* TASK C: HEALTHCARE RESOURCE UTILIZATION SUMMARY                        */
/* ======================================================================== */

proc datasets lib=work kill nolist; quit;

options nodate nonumber validvarname=v7 nofmterr missing=' ';

/* Set your libraries */
libname in  "/home/u64345048/RWD/Analysis"; 
libname out "/home/u64345048/RWD/output";
proc printto log="/home/u64345048/RWD/output/HRU_Summary.log" new;
run;

/* ========================================================= */
/* 1. Flatten HRU and Create Master Dataset (ADSL)           */
/* ========================================================= */
proc sql;
    /* Flatten encounter types into 1/0 flags per patient */
    create table hru_flat as
    select patient_id,
           max(case when strip(lowcase(encounter_type))="acute inpatient" then 1 else 0 end) as IP_Visit,
           max(case when strip(lowcase(encounter_type))="emergency department" then 1 else 0 end) as ED_Visit,
           max(case when strip(lowcase(encounter_type))="other" then 1 else 0 end) as Other_Visit,
           max(case when strip(lowcase(encounter_type))="outpatient" then 1 else 0 end) as OP_Visit
    from in.hru
    group by patient_id;

    /* Merge with Cohort to get cohortN (1=NOAC, 2=Warfarin, 3=Aspirin) */
    create table adsl as
    select c.patient_id,
           c.cohortN,
           coalesce(h.IP_Visit, 0) as IP_Visit,
           coalesce(h.ED_Visit, 0) as ED_Visit,
           coalesce(h.Other_Visit, 0) as Other_Visit,
           coalesce(h.OP_Visit, 0) as OP_Visit
    from in.cohort c
    left join hru_flat h on c.patient_id = h.patient_id;
quit;

/* Retrieve sample sizes dynamically for the column headers */
proc sql noprint;
    select count(*) into :n_noac trimmed from adsl where cohortN = 1;
    select count(*) into :n_warf trimmed from adsl where cohortN = 2;
    select count(*) into :n_asp trimmed from adsl where cohortN = 3;
    select count(*) into :n_tot trimmed from adsl;
quit;

/* Create a Total cohort group (cohortN = 99) */
data adsl_all;
    set adsl
        adsl(in=a);
    if a then cohortN = 99;
run;

/* ========================================================= */
/* 2. MACRO FOR EXACT HRU FORMATTING                         */
/* ========================================================= */
%macro cat_hru(var, p2_label, seq);
    /* Calculate the total "Yes" (1) counts for each variable */
    proc means data=adsl_all noprint sum;
        class cohortN;
        var &var;
        output out=sum_&var sum=yes_count;
    run;

    data fmt_&var;
        set sum_&var;
        where _TYPE_ = 1;
        length col_val $50;
        
        if missing(yes_count) then yes_count = 0;
        
        /* Fixed denominators based on validated cohort counts */
        if cohortN = 1 then pct = (yes_count / &n_noac) * 100;
        else if cohortN = 2 then pct = (yes_count / &n_warf) * 100;
        else if cohortN = 3 then pct = (yes_count / &n_asp) * 100;
        else if cohortN = 99 then pct = (yes_count / &n_tot) * 100;
        else pct = 0;
        
        /* Apply the exact formatting: XX (XX.XX) */
        if yes_count > 0 then col_val = strip(put(yes_count, 8.0)) || " (" || strip(put(pct, 8.2)) || ")";
        else col_val = "0 (0.00)";
        
        group = cohortN;
    run;

    proc transpose data=fmt_&var out=trans_&var(drop=_name_);
        id group;
        var col_val;
    run;

    data final_&var;
        length Parameter Category $100 _1 _2 _3 _99 $50;
        set trans_&var;
        
        /* Assign the overarching Parameter name to all rows so PROC REPORT can group them */
        Parameter = "Healthcare Visit: Encounter Type";
        Category = "&p2_label";
        seq = &seq;
        
        /* Clean missing categories perfectly */
        if _1 = "" then _1 = "0 (0.00)";
        if _2 = "" then _2 = "0 (0.00)";
        if _3 = "" then _3 = "0 (0.00)";
        if _99 = "" then _99 = "0 (0.00)";
    run;
%mend;

/* ========================================================= */
/* 3. RUN MACROS FOR REQUESTED LAYOUT                        */
/* ========================================================= */
%cat_hru(IP_Visit, Acute Inpatient, 1);
%cat_hru(ED_Visit, Emergency Department, 2);
%cat_hru(Other_Visit, Other, 3);
%cat_hru(OP_Visit, Outpatient, 4);

/* ========================================================= */
/* 4. COMBINE AND PRINT FINAL REPORT                         */
/* ========================================================= */
data final_report;
    set final_IP_Visit
        final_ED_Visit
        final_Other_Visit
        final_OP_Visit;
    
    rename _1 = NOAC
           _2 = Warfarin
           _3 = Aspirin
           _99 = Total;
run;

proc sort data=final_report; by seq; run;

/* ========================================================= */
/* 5. PRINT EXACT FORMAT TO PDF & RTF                        */
/* ========================================================= */
ods rtf file="/home/u64345048/RWD/output/HRU_Summary.rtf";

title1 "Healthcare Resource Utilization Summary";
title2 "Atrial fibrillation Patients received Aspirin, Warfarin and NOAC";

proc report data=final_report nowd split='|' style(header)=[font_weight=bold textalign=left];
    columns seq Parameter Category NOAC Warfarin Aspirin Total;
    
    define seq / order order=internal noprint;
    
    /* Using 'order=data' causes the text to print only on the first line of the group */
    define Parameter / order order=data "Parameter" style(column)=[width=2.5in textalign=left];
    define Category / display "Encounter Visits" style(column)=[width=2.0in textalign=left];
    
    /* Headers with exact dynamic N counts */
    define NOAC / display "NOAC|(N=&n_noac)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Warfarin / display "Warfarin|(N=&n_warf)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Aspirin / display "Aspirin|(N=&n_asp)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Total / display "TOTAL|(N=&n_tot)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
run;
ods rtf close;
title1;
title2;
proc printto;
run;