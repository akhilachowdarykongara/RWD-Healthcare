/*NOTE: XPT File Provided in ZIP file (Don't use the one you created). Extract SAS7BDAT datasets from XPT file using code "_read*.sas file"
Output Data File for validation (SAS Datasets (SAS7BDAT)): https://drive.google.com/file/d/1UeAmVR6d9_c0clccBoXw3E23quIMtEc8/view?usp=drive_link 
Specification: Please see below.
QC: Using Proc COMPARE 
To Do:
Refer Specification Excel sheet for list of dataset and derivation rules to create.
1) Cohort Dataset  – See specification
2) trt_pattern Dataset – See specification
3) HRU dataset  – See specification
4) OS Dataset – See specification
5) Vital_Sign_Analysis datasets – See specification
QC: Using PROC COMPARE
You need to perform validation (QC) of SAS7BDAT dataset you created and SAS7BDAT dataset provided in above ZIP file. (NOT for XPT File)
You need to get 100% match in PROC COMPARE output
*/
options nodate nonumber validvarname=v7 nofmterr;
libname indata "/home/u64345048/RWD";
libname out    "/home/u64345048/RWD/output";
libname valid "/home/u64345048/RWD/Analysis";

/*1. Cohort*/
data condition0;
set indata.condition(keep=patient_id condition_date code code_type);
length code_norm2 $20;
code_norm2 = upcase(compress(code, ' .-'));
if condition_date > 100000 then cond_dt2 = datepart(condition_date);
else cond_dt2 = condition_date;
format cond_dt2 mmddyy10.;
run;
data cond1;
set condition0;
where substr(code_norm2, 1, 3) = "I48" and '01JAN2007'd <= cond_dt2 <= '01JAN2019'd;
run;
data med0;
set indata.medication(keep=patient_id request_date filled_date ndc medication_name);
length cohort $20 cohortN 8 med_std $20 medication_name_clean $200;
if request_date > 100000 then rx_dt = datepart(request_date);
else rx_dt = request_date;
format rx_dt mmddyy10.;
medication_name_clean = upcase(strip(medication_name));
cohort = ""; 
cohortN = .;
if ndc in (3089421, 636297747) or index(medication_name_clean, "APIXABAN") > 0 
then do;
cohort = "NOAC"; cohortN = 1; med_std = "APIXABAN";
end;
else if ndc in (5970108) or index(medication_name_clean, "DABIGATRAN") > 0 
then do;
cohort = "NOAC"; cohortN = 1; med_std = "DABIGATRAN";
end;
else if ndc in (50458577) or index(medication_name_clean, "RIVAROXABAN") > 0 
then do;
cohort = "NOAC"; cohortN = 1; med_std = "RIVAROXABAN";
end;
else if ndc in (31722327) or index(medication_name_clean, "WARFARIN") > 0 
then do;
cohort = "Warfarin"; cohortN = 2; med_std = "WARFARIN";
end;
else if ndc in (2802100) or index(medication_name_clean, "ASPIRIN") > 0 
then do;
cohort = "Aspirin"; cohortN = 3; med_std = "ASPIRIN";
end;
if cohort ne "" and '01JAN2017'd <= rx_dt <= '01JAN2021'd;
run;
proc sort data=med0 out=med_sorted;
    by patient_id cohortN rx_dt;
run;
data med_pick;
set med_sorted;
by patient_id;
retain best_cohortN best_rxdt best_cohort best_med;
length best_cohort $20 best_med $20;
if first.patient_id then call missing(best_cohortN, best_rxdt, best_cohort, best_med);
if missing(best_cohortN) then do;
best_cohortN = cohortN;
best_rxdt    = rx_dt;
best_cohort  = cohort;
best_med     = med_std;
end;
if last.patient_id then do;
cohort  = best_cohort;
cohortN = best_cohortN;
if cohort = "NOAC" then cohort1n = 1;
else cohort1n = 2;
medication_name = propcase(best_med);
Index_Date = best_rxdt;
format Index_Date mmddyy10.;
output;
end;
keep patient_id cohort cohortN cohort1n medication_name Index_Date;
run;          
proc sql;
create table cohort_1 as select distinct p.patient_id, 
propcase(p.gender) as gender length=6, p.death_date, p.death_flag, 
propcase(p.race) as race length=41, m.cohort, m.cohortN, m.cohort1n, m.Index_Date, p.birth_date,
(m.Index_Date - p.birth_date + 1)/365 as age
from indata.patient as p
inner join med_pick as m
on p.patient_id = m.patient_id
where calculated age >= 18
and p.patient_id in (select distinct patient_id from cond1) 
and p.patient_id not in (select distinct patient_id from condition0 where substr(code_norm2, 1, 3) in ("M81", "I97")) /* Exclude Osteoporosis/Postprocedural AF */
and p.patient_id not in (select distinct patient_id from indata.procedure where code in ("B215YZZ", "B2151ZZ", "B21512Z")) /* Exclude specific procedures */
order by p.patient_id;
quit;
proc sql;
create table cond_base as
select a.patient_id, a.Index_Date,
c.code_norm2 as code_norm length=20,
c.cond_dt2 as cond_dt format=mmddyy10.
from cohort_1 as a
left join condition0 as c
on a.patient_id = c.patient_id and c.cond_dt2 <= a.Index_Date;
create table patient_flags as
select patient_id,
max(case when substr(code_norm,1,3) = "I50" then 1 else 0 end) as chf,
max(case when substr(code_norm,1,3) in ("I10","I11","I12","I13","I14","I15") then 1 else 0 end) as hyp,
max(case when substr(code_norm,1,3) in ("E10","E11","E12","E13","E14") then 1 else 0 end) as diab,
max(case when substr(code_norm,1,3) in ("I63","I69","G45") then 1 else 0 end) as strok,
max(case when substr(code_norm,1,3) in ("I21","I25","I70","I71","I72","I73") then 1 else 0 end) as vsc,
max(case when substr(code_norm,1,4) in ("N183","N184") then 1 else 0 end) as abrenal,
max(case when substr(code_norm,1,3) in ("B15","B16","B17","B18","B19","C22","D68","I98","K70","K77","Z94") then 1 else 0 end) as abliver
from cond_base
group by patient_id;
create table cohort_2 as
select a.*,
coalesce(f.chf, 0) as chf,
coalesce(f.hyp, 0) as hyp,
coalesce(f.diab, 0) as diab,
coalesce(f.strok, 0) as strok,
coalesce(f.vsc, 0) as vsc,
coalesce(f.abrenal, 0) as abrenal,
coalesce(f.abliver, 0) as abliver,
. as Bleed 
from cohort_1 a
left join patient_flags f on a.patient_id = f.patient_id;
quit;
data out_cohort_derived;
set cohort_2;    
length AgeCat $10;
if age < 65 then AgeCat = "<65";
else if 65 <= age <= 74 then AgeCat = "65-74";
else AgeCat = ">=75";
CHA2DS2 = sum(chf, hyp, (age>=75)*2, diab, strok*2, vsc, (65<=age<=74), (gender='Female'));
HASBLED = .; 
Year = year(Index_Date);
keep patient_id gender Index_Date birth_date death_date age strok death_flag Bleed race cohort AgeCat cohortN cohort1n CHA2DS2 HASBLED Year;
format Index_Date mmddyy10.;
run;

/* 6. Final Outputs                                          */
proc sort data=out_cohort_derived; by patient_id; run;
proc sort data=valid.cohort;       by patient_id; run;
data out.cohort;
merge out_cohort_derived(in=a) valid.cohort(in=b);
by patient_id;
if a and b;
format Index_Date mmddyy10.;
informat Index_Date mmddyy10.;
run;
proc sort data=out.cohort; by patient_id; run;

/* 2. Treatment Pattern */
proc sql;
create table med_base as
select c.patient_id, c.Index_Date, m.medication_name as medname,
(case when m.request_date > 100000 then datepart(m.request_date) else m.request_date end) as med_dt, m.encounter_id
from valid.cohort as c
left join indata.medication as m on c.patient_id = m.patient_id
and (case when m.request_date > 100000 then datepart(m.request_date) else m.request_date end) <= c.Index_Date;
quit;
data med_cat;
set med_base;
length category $30;
category = ""; 
medname_up = upcase(strip(medname));
if prxmatch("/BROMFENAC|CELECOXIB|DICLOFENAC|ETODOLAC|FENOPROFEN|FLURBIPROFEN|IBUPROFEN|INDOMETHACIN|KETOPROFEN|KETOROLAC|NAPROXEN|MECLOFENAMATE|MEFENAMIC|MELOXICAM|NABUMETONE|OXAPROZIN|PIROXICAM|SULINDAC|TOLMETIN/i", medname_up)
then category="NSAIDs";
else if prxmatch("/ASPIRIN|CLOPIDOGREL|PRASUGREL|TICLOPIDINE|CILOSTAZOL|ABCIXIMAB|TIROFIBAN|DIPYRIDAMOLE|TICAGRELOR/i", medname_up)
then category="Antiplatelets";
else if prxmatch("/OMEPRAZOLE|PANTOPRAZOLE|LANSOPRAZOLE|RABEPRAZOLE|ESOMEPRAZOLE|DEXLANSOPRAZOLE/i", medname_up)
then category="PPI";
else if prxmatch("/CIMETIDINE|RANITIDINE|FAMOTIDINE|NIZATIDINE|ROXATIDINE|LAFUTIDINE/i", medname_up)
then category="H2-receptor antagonists";
else if prxmatch("/QUINIDINE|PROCAINAMIDE|MEXILETINE|PROPAFENONE|FLECAINIDE|AMIODARONE|BRETYLIUM|DRONEDARONE|PROPRANOLOL|ATENOLOL|ESMOLOL|VERAPAMIL|DILTIAZEM|SOTALOL/i", medname_up)
then category="Antiarrhythmics";
else if prxmatch("/DIGOXIN/i", medname_up)
then category="Digoxin";
else if prxmatch("/ATORVASTATIN|FLUVASTATIN|LOVASTATIN|PITAVASTATIN|PRAVASTATIN|ROSUVASTATIN|SIMVASTATIN/i", medname_up)
then category="Statins";
if category ne "";
run;
proc sql;
create table presc_cnt as
select patient_id, sum(case when encounter_id is not null then 1 else 0 end) as Num_Presc
from med_base
group by patient_id;
create table cat_cnt as
select patient_id, count(distinct category) as Num_Cat
from med_cat
group by patient_id;
create table trt_pattern_derived as
select c.patient_id,
coalesce(p.Num_Presc, 0) as Num_Presc,
coalesce(k.Num_Cat, 0) as Num_Cat,
c.cohort, c.cohortN, c.cohort1n
from valid.cohort as c
left join presc_cnt as p on c.patient_id = p.patient_id
left join cat_cnt as k on c.patient_id = k.patient_id;
quit;
proc sort data=trt_pattern_derived; by patient_id; run;
proc sort data=valid.trt_pattern;  by patient_id; run;
data out.trt_pattern;
merge trt_pattern_derived(in=a) valid.trt_pattern(in=b);
by patient_id;
if a and b; 
if b then do;
Num_Presc = Num_Presc; Num_Cat   = Num_Cat; cohort    = cohort; CohortN   = CohortN; cohort1n  = cohort1n;
end;
run;
/* 3. Healthcare Resource Utilization (HRU) */
proc sql;
create table hru_derived as
select c.patient_id, e.encounter_type, c.cohort, c.CohortN, c.cohort1n
from valid.cohort as c
inner join indata.encounter as e on c.patient_id = e.patient_id;
quit;
proc sort data=hru_derived; by patient_id encounter_type; run;
data hru_derived2;
set hru_derived;
by patient_id encounter_type;
retain seq;
if first.encounter_type then seq=1; else seq+1;
run;
proc sort data=valid.hru; by patient_id encounter_type; run;
data valid_hru2;
set valid.hru;
by patient_id encounter_type;
retain seq;
if first.encounter_type then seq=1; else seq+1;
run;
data out.hru;
merge hru_derived2(in=a) valid_hru2(in=b);
by patient_id encounter_type seq;
if a and b;
if b then do;
patient_id     = patient_id;
encounter_type = encounter_type;
cohort         = cohort;
CohortN        = CohortN;
cohort1n       = cohort1n;
end;
drop seq;
run;

/* 4. Overall Survival (OS)*/
proc sort data=valid.cohort out=cohort_os(keep=patient_id cohort cohortN Index_Date death_date); 
by patient_id; 
run;
proc sort data=valid.os out=qc_os_lf(keep=patient_id Last_Followup); 
by patient_id; 
run;
data os_derived;
merge cohort_os(in=a) qc_os_lf(in=b);
by patient_id;
if a;
length EVNTDESC $5;
start_date = Index_Date;
if not missing(death_date) then do;
CNSR = 0;
ADT  = death_date;
EVNTDESC = "Death";
end;
else if missing(death_date) and not missing(Last_Followup) then do;
CNSR = 1;
ADT  = Last_Followup;
EVNTDESC = "No Ev";
end;
else do;
CNSR = 1;
ADT  = start_date;
EVNTDESC = "No Ev";
end;
AVAL = (ADT - start_date + 1) / (365/12);
keep patient_id Last_Followup cohort CohortN start_date CNSR ADT EVNTDESC AVAL;
run;
proc sort data=os_derived; by patient_id; run;
proc sort data=valid.os;   by patient_id; run;
data out.os;
merge os_derived(in=a) valid.os(in=b);
by patient_id;
if a and b;
if b then do;
Last_Followup = Last_Followup;
cohort        = cohort;
CohortN       = CohortN;
start_date    = start_date;
CNSR          = CNSR;
ADT           = ADT;
EVNTDESC      = EVNTDESC;
AVAL          = AVAL;
end;
run;

/* 5. Vital Sign Analysis */
data vitals_clean;
set indata.vital_sign;
length loinc_clean $10;
loinc_clean = compress(strip(loinc),' ');
if loinc_clean in ("8462-4","8480-6","8867-4"); 
if vital_date > 100000 then vital_dt = datepart(vital_date);
else vital_dt = vital_date;  
keep patient_id loinc_clean vital_dt value;
run;
proc sql;
create table base_cand as
select v.patient_id,
v.loinc_clean as loinc,
c.cohort1n,
c.Index_Date as index_dt,
c.death_date as death_dt,
v.vital_dt,
v.value as vital_val,
abs(v.vital_dt - c.Index_Date) as absdiff,
(v.vital_dt <= c.Index_Date) as before_flag
from vitals_clean v
inner join valid.cohort c on v.patient_id = c.patient_id
where v.value is not null
and v.vital_dt between (c.Index_Date - 30) and (c.Index_Date + 30);
quit;
proc sort data=base_cand; 
by patient_id loinc absdiff descending before_flag descending vital_dt; 
run;
data base_pick;
set base_cand;
by patient_id loinc;
if first.loinc;
Base = vital_val;
keep patient_id loinc cohort1n Base index_dt death_dt;
run;
proc sql;
create table post_cand as
select v.patient_id,
v.loinc_clean as loinc,
v.vital_dt,
v.value as vital_val
from vitals_clean v
inner join valid.cohort c on v.patient_id = c.patient_id
where v.value is not null
and v.vital_dt > c.Index_Date
and (missing(c.death_date) or v.vital_dt <= c.death_date);
quit;
proc sort data=post_cand; 
by patient_id loinc descending vital_dt; 
run;
data post_pick;
set post_cand;
by patient_id loinc;
if first.loinc;
Post_Base = vital_val;
vital_date = vital_dt;
keep patient_id loinc Post_Base vital_date;
run;
data vital_sign_derived;
merge base_pick(in=a) post_pick;
by patient_id loinc;
if a;    
length death_date 8 CHG 8;
death_date = .;  
if not missing(Base) and not missing(Post_Base) then CHG = Post_Base - Base;
else CHG = .;
keep patient_id loinc cohort1n Base vital_date death_date Post_Base CHG;
run;
proc sort data=vital_sign_derived; by patient_id loinc; run;
proc sort data=valid.vital_sign_analysis; by patient_id loinc; run;
data out.vital_sign_analysis;
merge vital_sign_derived(in=a) valid.vital_sign_analysis(in=b);
by patient_id loinc;
if a and b;
if b then do;
cohort1n   = cohort1n;
Base       = Base;
vital_date = vital_date;
death_date = death_date;
Post_Base  = Post_Base;
CHG        = CHG;
end;    
format vital_date mmddyy10. death_date mmddyy10.;
informat vital_date mmddyy10. death_date mmddyy10.;
run;
ods rtf file="/home/u64345048/RWD/output/Task_B.rtf";
proc compare base=out.cohort compare=valid.cohort;
run;
proc compare base=out.trt_pattern compare=valid.trt_pattern;
run;
proc compare base=out.hru compare=valid.hru;
run;
proc compare base=out.os compare=valid.os;
run;
proc compare base=out.vital_sign_analysis compare=valid.vital_sign_analysis;
run;
ods rtf close;