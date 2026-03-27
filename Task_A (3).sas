/*Task A: Convert all CSV File into SAS Dataset and then, XPT Files
Data File: https://drive.google.com/file/d/13lDkMlZmCA8TAyTjZgRIcUD5W_2BYZt2/view?usp=drive_link 
Input: 
	NOTE: CSV File Provided in ZIP file (Don't use other files)
Output Data File for validation: 
	NOTE: Compare with SAS7BDAT File Provided in ZIP file
To Do:
	Convert all CSV File into SAS Dataset 
	Keep all variables in character except for Date/Date-Time variables.
	Finally, convert to XPT Files
QC: Using PROC COMPARE
	You need to perform validation (QC) of SAS7BDAT dataset you created and SAS7BDAT dataset provided in above ZIP file. (NOT for XPT File)
	You need to get 100% match in PROC COMPARE output
*/
%let ehr=/home/u64345048/RWD;
libname ehr "/home/u64345048/RWD";
libname output "/home/u64345048/RWD/output";

/*Allergy Data*/
proc import datafile="&ehr/allergy.csv" out=allergyout dbms=csv replace;
getnames=yes; guessingrows=max;
run;
data allergy1;
length allergy_description $65.;
set allergyout;
   /* creating new character versions */
length encounter_id_c patient_id_c $30; 
encounter_id_c = strip(put(encounter_id, best30.));
patient_id_c   = strip(put(patient_id,   best30.));
format   allergy_description $65.;
informat allergy_description $65.;
    /*Replacing original names with character versions */
drop encounter_id patient_id;
rename encounter_id_c = encounter_id patient_id_c = patient_id; 
run;
data output.allergy;
set allergy1;
run;
PROC CPORT DATA=output.allergy FILE='/home/u64345048/RWD/xptfiles/allergy.xpt';
RUN;
proc printto; run;

/*Condition Data*/
proc import datafile="&ehr/condition.csv" out=conditionout dbms=csv replace;
getnames=yes; guessingrows=max;
run;
data conditionout1;
set conditionout;
format encounter_id E12.;
run;
data condition1;
set conditionout1;	
   /* creating new character versions */
length encounter_id_c patient_id_c $30;  
encounter_id_c = strip(put(encounter_id, 12.));
patient_id_c   = strip(put(patient_id, 12.));
    /*Replacing original names with character versions */
drop encounter_id patient_id;
rename encounter_id_c = encounter_id patient_id_c   = patient_id; 
run;
data output.condition;
retain encounter_id patient_id condition_date condition_type code_type code description 
	   diagnosis_rank present_on_admit data_source;
set condition1;
run;
proc contents data=output.condition;
run;
PROC CPORT DATA=output.condition FILE='/home/u64345048/RWD/xptfiles/condition.xpt';
RUN;
proc printto; run;

/*encounter*/
proc import datafile="&ehr/encounter.csv" out=encounterout dbms=csv replace;
getnames=yes; guessingrows=max;
run;
data encounterout1;
set encounterout;
format encounter_id E12.;
run;
data encounter1;
set encounterout1;
length encounter_id_c $30 patient_id_c $30;
encounter_id_c=strip(put(encounter_id, 12.));
patient_id_c=strip(put(patient_id, 12.));
drop encounter_id patient_id;
rename encounter_id_c = encounter_id
	   patient_id_c = patient_id;
run;
data output.encounter;
retain encounter_id patient_id encounter_type encounter_start_date encounter_end_date admit_source_code
	   admit_source_description admit_type_code admit_type_description discharge_disposition_code
	   discharge_disposition_descriptio physician_npi location facility_npi ms_drg paid_amount data_source
;
set encounter1;
run;
PROC CPORT DATA=output.encounter FILE='/home/u64345048/RWD/xptfiles/encounter.xpt';
RUN;
proc printto; run;

/*Lab Data*/
proc import datafile="&ehr/lab.csv" out=labout dbms=csv replace;
getnames=yes; guessingrows=max;
run;
proc contents data=ehr.lab;
run;
proc contents data=labout;
run;
data output.lab;
length loinc $10.;
set labout;
format loinc $7.;
informat loinc $7.;
length encounter_id_c $30 patient_id_c $30;
encounter_id_c=strip(put(encounter_id, 30.));
patient_id_c=strip(put(patient_id, 30.));
drop encounter_id patient_id;
rename encounter_id_c = encounter_id patient_id_c = patient_id;
run;
ods rtf close;
PROC CPORT DATA=output.lab FILE='/home/u64345048/RWD/xptfiles/lab.xpt';
RUN;
proc printto; run;

/*Location Data*/
proc import datafile="&ehr/location.csv" out=output.location dbms=csv replace;
getnames=yes; guessingrows=max;
run;
PROC CPORT DATA=output.location FILE='/home/u64345048/RWD/xptfiles/location.xpt';
RUN;
proc printto; run;

/*Medication Data*/
proc import datafile="&ehr/medication.csv" out=medicationout dbms=csv replace;
getnames=yes; guessingrows=max;
run;
data output.medication;
set medicationout;
format encounter_id E12.;
length encounter_id_c patient_id_c $30;
encounter_id_c=strip(put(encounter_id, 12.));
patient_id_c=strip(put(patient_id, 30.));
drop encounter_id patient_id Var20-Var34;
rename encounter_id_c = encounter_id patient_id_c = patient_id;
run;
PROC CPORT DATA=output.medication FILE='/home/u64345048/RWD/xptfiles/medication.xpt';
RUN;
proc printto; run;

/*Patient Data*/
proc import datafile="&ehr/patient.csv" out=patientout dbms=csv replace; 
getnames=yes; guessingrows=max;
run;
data output.patient;
set patientout;
length patient_id_c $30;
patient_id_c = strip(put(patient_id,30.));
drop patient_id Var17;
rename patient_id_c = patient_id;
run;
PROC CPORT DATA=output.patient FILE='/home/u64345048/RWD/xptfiles/patient.xpt';
RUN;
proc printto; run;

/*Practitioner Data*/
proc import datafile="&ehr/practitioner.csv" out=output.practitioner dbms=csv replace;
getnames=yes; guessingrows=max;
run;
PROC CPORT DATA=output.practitioner FILE='/home/u64345048/RWD/xptfiles/practitioner.xpt';
RUN;
proc printto; run;

/*Procedure Data*/
proc import datafile="&ehr/procedure.csv" out=procout dbms=csv replace;
getnames=yes; guessingrows=max;
run;
data output.procedure;
set procout;
format encounter_id E12.;
length encounter_id_c patient_id_c $30;
encounter_id_c=strip(put(encounter_id, 12.));
patient_id_c=strip(put(patient_id, 30.));
drop encounter_id patient_id;
rename encounter_id_c = encounter_id patient_id_c = patient_id;
run;
PROC CPORT DATA=output.procedure FILE='/home/u64345048/RWD/xptfiles/procedure.xpt';
RUN;
proc printto; run;

/*Vital_sign*/
proc import datafile="&ehr/vital_sign.csv" out=vital dbms=csv replace;
getnames=yes; guessingrows=max;
run;
data output.vital_sign;
set vital;
length loinc_c $10;
length encounter_id_c patient_id_c $30; 
loinc_c=substr(loinc1,4,6);
encounter_id_c=strip(put(encounter_id, 12.));
patient_id_c=strip(put(patient_id, 30.));
drop encounter_id patient_id loinc1 loinc var11;
rename encounter_id_c = encounter_id patient_id_c = patient_id loinc_c=loinc;
run;
proc compare base=output.vital_sign compare=ehr.vital_sign;
run;
libname xptfile xport "/home/u64343439/RWD/xptfiles/allergy.xpt";
PROC CPORT DATA=output.vital_sign FILE='/home/u64345048/RWD/xptfiles/vital_sign.xpt';
RUN;
proc printto; run;
ods rtf file="/home/u64345048/RWD/output/Task_A.rtf";
proc compare base=output.allergy compare=ehr.allergy listall; 
run;
proc compare base=output.condition compare=ehr.condition listall; 
run;
proc compare base=output.encounter compare=ehr.encounter;
run;
proc compare base=output.lab compare=ehr.lab;
run;
proc compare base=output.location compare=ehr.location;
run;
proc compare base=output.medication compare=ehr.medication;
run;
proc compare base=output.patient compare=ehr.patient;
run;
proc compare base=output.practitioner compare=ehr.practitioner;
run;
proc compare base=output.procedure compare=ehr.procedure;
run;
ods rtf close;