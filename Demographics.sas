/* TASK C: DEMOGRAPHIC AND BASELINE CHARACTERISTICS REPORT */
/* 0. Clean the WORK library to prevent any residual variable type conflicts */
proc datasets lib=work kill nolist; quit;
options nodate nonumber validvarname=v7 nofmterr missing=' ';
/* Set your libraries */
libname in  "/home/u64345048/RWD/Analysis"; 
libname out "/home/u64345048/RWD/output";
proc printto log="/home/u64345048/RWD/output/Demographics.log" new;
run;

/* ========================================================= */
/* 1. Create Master Analysis Dataset (ADSL)                  */
/* ========================================================= */
data adsl;
    set in.cohort;
    
    /* 1a. Standardize Age Categories */
    length AgeCat_clean $10;
    if age < 65 then AgeCat_clean = "<65";
    else if 65 <= age <= 75 then AgeCat_clean = "65-75";
    else if age > 75 then AgeCat_clean = ">75";
    
    /* 1b. Categorize CHA2DS2-VASc */
    length CHA2DS2_cat $10;
    if not missing(CHA2DS2) then do;
        if CHA2DS2 <= 2 then CHA2DS2_cat = "0-2";
        else if CHA2DS2 = 3 then CHA2DS2_cat = "3";
        else if CHA2DS2 = 4 then CHA2DS2_cat = "4";
        else if CHA2DS2 >= 5 then CHA2DS2_cat = ">=5";
    end;
    
    /* 1c. Categorize HAS-BLED */
    length HASBLED_cat $10;
    if not missing(HASBLED) then do;
        if HASBLED <= 2 then HASBLED_cat = "0-2";
        else if HASBLED >= 3 then HASBLED_cat = ">=3";
    end;
run;

/* Create a Total cohort group (cohortN = 99) */
data adsl_all;
    set adsl
        adsl(in=a);
    if a then cohortN = 99;
run;

/* ========================================================= */
/* 2. MACROS FOR EXACT FORMATTING                            */
/* ========================================================= */

/* Macro 1: Age (Full Continuous Spread) */
%macro cont_age(var, label, seq);
    proc means data=adsl_all noprint;
        class cohortN;
        var &var;
        output out=out_&var n=n mean=mean std=std median=median min=min max=max;
    run;

    data fmt_&var;
        set out_&var;
        where _TYPE_ = 1;
        length row_label $100 col_val $50 row_order_char $50;
        
        row_order_char = "1"; row_label = "  N"; col_val = strip(put(n, 8.0)); group = cohortN; output;
        row_order_char = "2"; row_label = "  Mean"; col_val = strip(put(mean, 8.1)); group = cohortN; output;
        row_order_char = "3"; row_label = "  Median"; col_val = strip(put(median, 8.1)); group = cohortN; output;
        row_order_char = "4"; row_label = "  Min, Max"; col_val = strip(put(min, 8.1)) || ", " || strip(put(max, 8.1)); group = cohortN; output;
        row_order_char = "5"; row_label = "  Standard Deviation"; col_val = strip(put(std, 8.1)); group = cohortN; output;
    run;

    proc sort data=fmt_&var; by row_order_char row_label; run;

    proc transpose data=fmt_&var out=trans_&var(drop=_name_);
        by row_order_char row_label; id group; var col_val;
    run;

    data final_&var;
        length Category $100 label $100 _1 _2 _3 _99 $50; 
        set trans_&var;
        Category = "&label"; label = row_label; seq = &seq;
        if _1 = "" then _1 = " "; if _2 = "" then _2 = " "; if _3 = "" then _3 = " "; if _99 = "" then _99 = " ";
    run;
%mend;

/* Macro 2: Single Line Continuous (Mean (SD) for Scores) */
%macro cont_single(var, label, seq);
    proc means data=adsl_all noprint;
        class cohortN;
        var &var;
        output out=out_&var mean=mean std=std;
    run;

    data fmt_&var;
        set out_&var;
        where _TYPE_ = 1;
        length row_label $100 col_val $50 row_order_char $50;
        
        row_order_char = "0"; /* Set to 0 so Mean (SD) appears above categories */
        row_label = "  Mean (SD)"; 
        
        if missing(mean) then col_val = " ";
        else col_val = strip(put(mean, 8.1)) || " (" || strip(put(std, 8.1)) || ")";
        
        group = cohortN; output;
    run;

    proc sort data=fmt_&var; by row_order_char row_label; run;

    proc transpose data=fmt_&var out=trans_&var(drop=_name_);
        by row_order_char row_label; id group; var col_val;
    run;

    data final_&var;
        length Category $100 label $100 _1 _2 _3 _99 $50; 
        set trans_&var;
        Category = "&label"; label = row_label; seq = &seq;
        if _1 = "" then _1 = " "; if _2 = "" then _2 = " "; if _3 = "" then _3 = " "; if _99 = "" then _99 = " ";
    run;
%mend;

/* Macro 3: Categorical Variables */
%macro cat(var, label, seq);
    proc freq data=adsl_all noprint;
        tables &var * cohortN / out=freq_&var outexpect;
    run;

    data fmt_&var;
        set freq_&var;
        length row_label $100 col_val $50 row_order_char $50;
        
        if cohortN = 1 then pct = (COUNT / 194) * 100;
        else if cohortN = 2 then pct = (COUNT / 28) * 100;
        else if cohortN = 3 then pct = (COUNT / 60) * 100;
        else if cohortN = 99 then pct = (COUNT / 282) * 100;
        
        row_label = "  " || strip(vvalue(&var));
        
        /* Custom Row Ordering Logic */
        if "&var" = "gender" then do;
            if strip(&var) = "Male" then row_order_char = "1"; else row_order_char = "2";
        end;
        else if "&var" = "race" then do;
            if strip(&var) = "White" then row_order_char="1";
            else if strip(&var) = "Black or African American" then row_order_char="2";
            else if strip(&var) = "Asian" then row_order_char="3";
            else if strip(&var) = "American Indian or Alaska Native" then row_order_char="4";
            else if strip(&var) = "Native Hawaiian or Other Pacific Islander" then row_order_char="5";
            else if strip(&var) = "Other Race" then row_order_char="6";
            else if strip(&var) = "Unknown" then row_order_char="7";
            else row_order_char="8";
        end;
        else if "&var" = "CHA2DS2_cat" then do;
            if strip(&var) = "0-2" then row_order_char="1";
            else if strip(&var) = "3" then row_order_char="2";
            else if strip(&var) = "4" then row_order_char="3";
            else if strip(&var) = ">=5" then do; row_order_char="4"; row_label="  >=5"; end;
        end;
        else if "&var" = "HASBLED_cat" then do;
            if strip(&var) = "0-2" then row_order_char="1";
            else if strip(&var) = ">=3" then do; row_order_char="2"; row_label="  >=3"; end;
        end;
        else if "&var" = "AgeCat_clean" then do;
            if strip(&var) = "<65" then row_order_char="1";
            else if strip(&var) = "65-75" then row_order_char="2";
            else if strip(&var) = ">75" then row_order_char="3";
        end;
        else row_order_char = strip(vvalue(&var)); /* For Year */
        
        if COUNT > 0 then col_val = strip(put(COUNT, 8.0)) || " (" || strip(put(pct, 8.1)) || ")";
        else col_val = "0 (0.0)";
        
        if not missing(&var) then do; group = cohortN; output; end;
    run;

    proc sort data=fmt_&var; by row_order_char row_label; run;

    proc transpose data=fmt_&var out=trans_&var(drop=_name_);
        by row_order_char row_label; id group; var col_val;
    run;

    data final_&var;
        length Category $100 label $100 _1 _2 _3 _99 $50;
        set trans_&var;
        Category = "&label"; label = row_label; seq = &seq;
        if _1 = "" then _1 = "0 (0.0)"; if _2 = "" then _2 = "0 (0.0)"; if _3 = "" then _3 = "0 (0.0)"; if _99 = "" then _99 = "0 (0.0)";
    run;
%mend;

/* ========================================================= */
/* 3. RUN MACROS FOR REQUESTED VARIABLES ONLY                */
/* ========================================================= */
%cont_age(age, Age, 1);
%cat(gender, Gender (%), 2);
%cat(race, Race (%), 3);

/* By sharing SEQ=4, these group perfectly under CHA2DS2 header */
%cont_single(CHA2DS2, CHA2DS2-VASc Score, 4);
%cat(CHA2DS2_cat, CHA2DS2-VASc Score, 4);

/* By sharing SEQ=5, these group perfectly under HASBLED header */
%cont_single(HASBLED, HAS-BLED Score, 5);
%cat(HASBLED_cat, HAS-BLED Score, 5);

%cat(AgeCat_clean, Age Categorization (%), 6);
%cat(Year, Year of Diagnosis of AF, 7);

/* ========================================================= */
/* 4. COMBINE AND PRINT FINAL REPORT                         */
/* ========================================================= */
data final_report;
    set final_age final_gender final_race 
        final_CHA2DS2 final_CHA2DS2_cat 
        final_HASBLED final_HASBLED_cat 
        final_AgeCat_clean final_Year;
    
    rename _3 = Aspirin
           _2 = Warfarin
           _1 = NOAC
           _99 = Total;
run;

proc sort data=final_report; by seq row_order_char; run;

/* Print to PDF and RTF */
ods rtf file="/home/u64345048/RWD/output/Demographics.rtf";
title1 "Demographic and Baseline Characteristics Summary";
title2 "Atrial fibrillation Patients received Aspirin, Warfarin and NOAC";
proc report data=final_report nowd split='|' style(header)=[font_weight=bold textalign=left];
    columns Category label Aspirin Warfarin NOAC Total;
    
    define Category / order order=internal noprint;
    define label / display " " style(column)=[width=3.5in textalign=left];
    define Aspirin / display "ASPIRIN|(N=60)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Warfarin / display "WARFARIN|(N=28)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define NOAC / display "NOAC|(N=194)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    define Total / display "TOTAL|(N=282)" style(column)=[width=1.2in textalign=center] style(header)=[textalign=center];
    
    compute before Category;
        line Category $100.;
    endcomp;
run;
ods rtf close;
title1;
title2;
proc printto;
run;