/* TASK C: Effectiveness EndPoints_CVS -  REPORT */
proc datasets lib=work kill nolist; quit;

options nodate nonumber validvarname=v7 nofmterr missing=' ';

/*libraries */
libname in  "/home/u64345048/RWD/Analysis"; 
libname out "/home/u64345048/RWD/output";
proc printto log="/home/u64345048/RWD/output/EndPoints.log" new;
run;

/* ========================================================= */
/* 1. Create Analysis Dataset for Vital Signs                */
/* ========================================================= */
proc sort data=in.cohort out=cohort_sorted(keep=patient_id cohort1n); 
    by patient_id; 
run;

proc sort data=in.vital_sign_analysis out=vitals_sorted(keep=patient_id loinc CHG); 
    by patient_id; 
run;

data adsl_vitals;
    merge cohort_sorted(in=a) vitals_sorted(in=b);
    by patient_id;
    if a and b and not missing(CHG); /* Keep only patients with a valid change score */
    
    /* Map LOINC codes to Clinical Parameters and define sorting order */
    length Parameter $50;
    if strip(loinc) = "8867-4" then do; 
        Parameter = "Heart Rate"; 
        param_ord = 1; 
    end;
    else if strip(loinc) = "8480-6" then do; 
        Parameter = "Systolic Blood Pressure"; 
        param_ord = 2; 
    end;
    else if strip(loinc) = "8462-4" then do; 
        Parameter = "Diastolic Blood Pressure"; 
        param_ord = 3; 
    end;
run;

/* ========================================================= */
/* 2. Calculate Means, SE, CIs, and Min/Max                  */
/* ========================================================= */
proc sort data=adsl_vitals; by param_ord Parameter cohort1n; run;

proc means data=adsl_vitals noprint;
    by param_ord Parameter cohort1n;
    var CHG;
    output out=vitals_stats 
           mean=mean stderr=se lclm=lclm uclm=uclm min=min max=max;
run;

/* Format the Statistics into specific strings */
data fmt_stats;
    set vitals_stats;
    length col_val $50 Statistics $50;
    
    stat_ord = 1; 
    Statistics = "Mean (SE)"; 
    col_val = strip(put(mean, 8.1)) || " (" || strip(put(se, 8.2)) || ")"; 
    output;
    
    stat_ord = 2; 
    Statistics = "95% CI"; 
    col_val = "(" || strip(put(lclm, 8.2)) || ", " || strip(put(uclm, 8.2)) || ")"; 
    output;
    
    stat_ord = 3; 
    Statistics = "Min, Max"; 
    col_val = "(" || strip(put(min, 8.1)) || ", " || strip(put(max, 8.1)) || ")"; 
    output;
    
    keep param_ord Parameter cohort1n stat_ord Statistics col_val;
run;

/* Transpose groups (1=NOAC, 2=Comparator) into Columns */
proc sort data=fmt_stats; by param_ord Parameter stat_ord Statistics; run;

proc transpose data=fmt_stats out=t_stats(drop=_name_);
    by param_ord Parameter stat_ord Statistics;
    id cohort1n;
    var col_val;
run;

/* Secure missing transpositions */
data t_stats_clean;
    length _1 _2 $50;
    set t_stats;
    if _1="" then _1=" ";
    if _2="" then _2=" ";
run;

/* ========================================================= */
/* 3. Perform T-Tests to Compare Cohorts                     */
/* ========================================================= */
ods select none;
ods output ttests=ttest_out;
proc ttest data=adsl_vitals;
    class cohort1n; /* Compares NOAC (1) vs Aspirin+Warfarin (2) */
    var CHG;
    by param_ord Parameter;
run;
ods select all;

/* Format the P-Value Row */
data fmt_ttest;
    set ttest_out;
    where Method = "Pooled"; /* Standard equal variance assumption */
    
    length Statistics _1 _2 $50;
    Statistics = "T Test P Value";
    
    /* Format extreme P-Values */
    if Probt < 0.0001 then _1 = "<0.0001";
    else _1 = strip(put(Probt, 8.4));
    
    _2 = " "; /* Leave Comparator column blank for the P-Value row */
    stat_ord = 4;
    
    keep param_ord Parameter stat_ord Statistics _1 _2;
run;

/* ========================================================= */
/* 4. Combine and Print Final Report                         */
/* ========================================================= */
data final_report;
    set t_stats_clean fmt_ttest;
    rename _1 = NOAC 
           _2 = Comparator;
run;

proc sort data=final_report; 
    by param_ord stat_ord; 
run;

/* Output to PDF and RTF */
ods rtf file="/home/u64345048/RWD/output/Effectiveness_Endpoints_cvs.rtf" ;
title1 "Summary of Change in CV Parameters from Index Date to Last available observations";
title2 "AF Subjects with Aspirin Warfarin or NOAC";

proc report data=final_report nowd split='|' style(header)=[font_weight=bold textalign=left];
    columns param_ord Parameter stat_ord Statistics NOAC Comparator;
    
    define param_ord / order order=internal noprint;
    define stat_ord / order order=internal noprint;
    
    /* order=data ensures the Parameter name only prints on the first row of its group */
    define Parameter / order order=data "Parameter" style(column)=[width=2.0in textalign=left font_weight=bold];
    
    define Statistics / display "Statistics" style(column)=[width=1.5in textalign=left];
    define NOAC / display "NOAC" style(column)=[width=1.5in textalign=center] style(header)=[textalign=center];
    define Comparator / display "Aspirin + Warfarin" style(column)=[width=1.5in textalign=center] style(header)=[textalign=center];
    
    compute after param_ord;
        line ' ';
    endcomp;
run;
ods rtf close;
title1;
title2;
proc printto;
run;