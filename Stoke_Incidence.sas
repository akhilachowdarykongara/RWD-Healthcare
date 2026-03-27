/* ======================================================================== */
/* TASK C: Stoke_Incidence REPORT                                           */
/* ======================================================================== */

/* 0. Clean the WORK library to prevent any residual variable type conflicts */
proc datasets lib=work kill nolist; quit;

options nodate nonumber validvarname=v7 nofmterr missing=' ';

/* Set your libraries */
libname in  "/home/u64345048/RWD/Analysis"; 
libname out "/home/u64345048/RWD/output";
proc printto log="/home/u64345048/RWD/output/Stoke_Incidence.log" new;
run;

/* ========================================================= */
/* 1. Create Analysis Dataset (ADSL)                         */
/* ========================================================= */
data adsl;
    set in.cohort;
    
    /* Ensure missing flags are securely treated as 0 (No Event) */
    Bleed_Clean = coalesce(Bleed, 0);
    STROK_Clean = coalesce(STROK, 0);
    
    /* cohort1n: 1 = NOAC, 2 = Aspirin/Warfarin (Comparator) */
run;

/* Retrieve sample sizes for the column headers */
proc sql noprint;
    select count(*) into :n_noac trimmed from adsl where cohort1n = 1;
    select count(*) into :n_comp trimmed from adsl where cohort1n = 2;
quit;

/* ========================================================= */
/* 2. MACRO FOR STATISTICAL CALCULATIONS & FORMATTING        */
/* ========================================================= */
%macro risk_table(var, param_label, order);
    
    /* Step A: Calculate Chi-Square P-Value */
    ods select none;
    ods output ChiSq=chi_&var;
    proc freq data=adsl;
        tables &var * cohort1n / chisq;
    run;
    ods select all;
    
    %let pval = NA;
    data _null_;
        set chi_&var;
        where Statistic="Chi-Square";
        if not missing(Prob) then do;
            if Prob < 0.0001 then call symputx('pval', "<0.0001");
            else call symputx('pval', strip(put(Prob, 8.4)));
        end;
    run;

    /* Step B: Calculate Proportions (event_n / total_N) */
    /* FIX: Changed N and n to distinct names because SAS is case-insensitive */
    proc sql;
        create table counts_&var as
        select cohort1n,
               count(*) as total_N,
               sum(case when &var = 1 then 1 else 0 end) as event_n
        from adsl
        where cohort1n in (1, 2)
        group by cohort1n;
    quit;

    /* Step C: Calculate 95% CI (Wald) & Format Strings */
    data stats_&var;
        set counts_&var;
        p = event_n / total_N;
        pct = p * 100;
        
        /* Standard Error for Binomial Proportion */
        se = sqrt((p * (1 - p)) / total_N);
        
        lower = (p - 1.96 * se) * 100;
        upper = (p + 1.96 * se) * 100;
        
        /* Bound limits securely between 0 and 100 */
        if lower < 0 then lower = 0;
        if upper > 100 then upper = 100;
        
        prop_str = strip(put(event_n, 8.0)) || "/" || strip(put(total_N, 8.0)) || " (" || strip(put(pct, 8.1)) || "%)";
        ci_str = "(" || strip(put(lower, 8.2)) || ", " || strip(put(upper, 8.2)) || ")";
    run;

    /* Step D: Transpose and Combine Rows */
    proc transpose data=stats_&var out=t_prop_&var(drop=_name_); var prop_str; id cohort1n; run;
    proc transpose data=stats_&var out=t_ci_&var(drop=_name_); var ci_str; id cohort1n; run;

    data final_&var;
        length Parameter $50 label $50 NOAC Comparator $50;
        set t_prop_&var (in=in1) t_ci_&var (in=in2);
        
        Parameter = "&param_label";
        ord = &order;
        
        if in1 then do; label = "Proportion (n/N)"; sub_ord = 1; end;
        if in2 then do; label = "(95% CI)"; sub_ord = 2; end;
        
        NOAC = _1;
        Comparator = _2;
        
        if NOAC = "" then NOAC = "0/0 (0.0%)";
        if Comparator = "" then Comparator = "0/0 (0.0%)";
        
        output;
        
        /* Append the Chi-Square Row at the bottom of the section */
        if in2 then do;
            label = "Chi-Square P Value";
            NOAC = symget('pval');
            Comparator = "";
            sub_ord = 3;
            output;
        end;
    run;

%mend;

/* ========================================================= */
/* 3. EXECUTE MACROS & COMBINE                               */
/* ========================================================= */
%risk_table(Bleed_Clean, Bleeding, 1);
%risk_table(STROK_Clean, Stroke, 2);

data final_report;
    set final_Bleed_Clean final_STROK_Clean;
run;

proc sort data=final_report; by ord sub_ord; run;

/* ========================================================= */
/* 4. PRINT EXACT FORMAT TO PDF & RTF                        */
/* ========================================================= */
ods rtf file="/home/u64345048/RWD/output/Stoke_Incidence.rtf";

title1 "Summary of Stroke & Bleeding Occurrence - Binary Analysis";
title2 "AF Subjects with Aspirin Warfarin or NOAC";

proc report data=final_report nowd split='|' style(header)=[font_weight=bold textalign=center];
    columns ord Parameter label ("Cohorts" NOAC Comparator);
    
    define ord / order order=internal noprint;
    
    /* Order=data ensures the parameter name only prints on the first row of its group */
    define Parameter / order order=data "Parameter" style(column)=[width=1.0in textalign=left font_weight=bold];
    
    define label / display " " style(column)=[width=2.0in textalign=left];
    define NOAC / display "NOAC (n=&n_noac)" style(column)=[width=1.5in textalign=center];
    define Comparator / display "Aspirin + Warfarin (n=&n_comp)" style(column)=[width=1.8in textalign=center];
    
    compute after ord;
        line ' ';
    endcomp;
run;
ods rtf close;
title1;
title2;
proc printto;
run;