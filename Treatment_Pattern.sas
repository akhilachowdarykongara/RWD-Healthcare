/* ======================================================================== */
/* TASK C: TREATMENT PATTERN SUMMARY (TABLE 4)                              */
/* ======================================================================== */

proc datasets lib=work kill nolist; quit;

options nodate nonumber validvarname=v7 nofmterr missing=' ';

/* Seting libraries */
/* Set your libraries */
libname in  "/home/u64345048/RWD/Analysis"; 
libname out "/home/u64345048/RWD/output";
proc printto log="/home/u64345048/RWD/output/Treatment_Pattern.log" new;
run;

/* ========================================================= */
/* 1. Create Master Analysis Dataset & Categorize Data       */
/* ========================================================= */
data adsl;
    merge in.cohort(in=a) 
          in.trt_pattern(keep=patient_id Num_Presc Num_Cat);
    by patient_id;
    if a; /* Keep only validated cohort patients */
    
    /* 1A. Categorize Number of Treatment Categories */
    length Cat_Grp $20;
    if missing(Num_Cat) or Num_Cat <= 1 then Cat_Grp = "1";
    else if Num_Cat >= 2 then Cat_Grp = "2 or More";
    
    /* 1B. Categorize Number of Prescriptions */
    length Presc_Grp $20;
    if missing(Num_Presc) or Num_Presc <= 2 then Presc_Grp = "1-2"; 
    else if Num_Presc = 3 then Presc_Grp = "3";
    else if Num_Presc = 4 then Presc_Grp = "4";
    else if Num_Presc >= 5 then Presc_Grp = "5 or More";
run;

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
/* 2. CREATE SKELETON DATASETS TO FORCE ALL ROWS TO PRINT    */
/* ========================================================= */
data shell_Cat_Grp;
    length Category $100 row_order_char $50;
    Category="1"; row_order_char="1"; output;
    Category="2 or More"; row_order_char="2"; output;
run;

data shell_Presc_Grp;
    length Category $100 row_order_char $50;
    Category="1-2"; row_order_char="1"; output;
    Category="3"; row_order_char="2"; output;
    Category="4"; row_order_char="3"; output;
    Category="5 or More"; row_order_char="4"; output;
run;

/* ========================================================= */
/* 3. MACRO FOR CATEGORICAL FORMATTING WITH SKELETON MERGE   */
/* ========================================================= */
%macro trt_table(var, param_label, seq, shell_data);
    /* Calculate Frequencies */
    proc freq data=adsl_all noprint;
        tables &var * cohortN / out=freq_&var outexpect;
    run;

    /* Calculate Percentages & Format Strings */
    data fmt_&var;
        set freq_&var;
        length Category $100 col_val $50;
        
        if cohortN = 1 then pct = (COUNT / &n_noac) * 100;
        else if cohortN = 2 then pct = (COUNT / &n_warf) * 100;
        else if cohortN = 3 then pct = (COUNT / &n_asp) * 100;
        else if cohortN = 99 then pct = (COUNT / &n_tot) * 100;
        else pct = 0;
        
        Category = strip(vvalue(&var));
        
        if COUNT > 0 then col_val = strip(put(COUNT, 8.0)) || " (" || strip(put(pct, 8.2)) || ")";
        else col_val = "0 (0.00)";
        
        group = cohortN;
    run;

    proc sort data=fmt_&var; by Category; run;

    /* Transpose to column format */
    proc transpose data=fmt_&var out=trans_&var(drop=_name_);
        by Category; 
        id group; 
        var col_val;
    run;

    proc sort data=trans_&var; by Category; run;
    proc sort data=&shell_data; by Category; run;

    /* Merge with the Skeleton to guarantee no rows go missing */
    data final_&var;
        merge &shell_data(in=a) trans_&var(in=b);
        by Category;
        if a; /* Force keep every row in the skeleton */
        
        length Parameter $100 _1 _2 _3 _99 $50;
        Parameter = "&param_label";
        seq = &seq;
        
        /* Clean missing categories perfectly with 0 (0.00) */
        if _1 = "" then _1 = "0 (0.00)";
        if _2 = "" then _2 = "0 (0.00)";
        if _3 = "" then _3 = "0 (0.00)";
        if _99 = "" then _99 = "0 (0.00)";
    run;
%mend;

/* ========================================================= */
/* 4. EXECUTE MACROS & COMBINE                               */
/* ========================================================= */
%trt_table(Cat_Grp, Number of Different AF Treatment Category Received, 1, shell_Cat_Grp);
%trt_table(Presc_Grp, Number of Prescriptions, 2, shell_Presc_Grp);

data final_report;
    set final_Cat_Grp
        final_Presc_Grp;
    
    /* Map transposed numeric cohorts to standard names */
    rename _1 = NOAC
           _2 = Warfarin
           _3 = Aspirin
           _99 = Total;
run;

/* Sort by Sequence and the forced Row Order from the Skeleton */
proc sort data=final_report; by seq row_order_char; run;

/* ========================================================= */
/* 5. PRINT EXACT FORMAT TO PDF & RTF                        */
/* ========================================================= */
ods rtf file="/home/u64345048/RWD/output/Treatment_Pattern.rtf";

title1 "Drug Treatment Pattern Summary";
title2 "Atrial fibrillation Patients received Aspirin, Warfarin and NOAC";

proc report data=final_report nowd split='|' style(header)=[font_weight=bold textalign=left];
    columns seq Parameter Category NOAC Warfarin Aspirin Total;
    
    define seq / order order=internal noprint;
    
    /* order=data ensures the parameter name only prints on the top row of its group */
    define Parameter / order order=data "Parameter" style(column)=[width=3.2in textalign=left];
    define Category / display "Category" style(column)=[width=1.0in textalign=left];
    
    /* Dynamic Headers reflecting exact N counts */
    define NOAC / display "NOAC|(N=&n_noac)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Warfarin / display "Warfarin|(N=&n_warf)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Aspirin / display "Aspirin|(N=&n_asp)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Total / display "TOTAL|(N=&n_tot)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];

    compute after seq;
        line ' ';
    endcomp;
run;

ods rtf close;
title1;
title2;
proc printto;
run;