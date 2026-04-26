/********************************************************************
 DRP DO-FILE
 Women's employment & digital financial inclusion 
********************************************************************/

clear all
set more off
set linesize 120

/********************************************************************
 0) PATHS (EDIT THESE TWO LINES)
********************************************************************/
global ROOT  "C:\Users\user\OneDrive\Documents\GitHub\DRP-GlobalFindexData2025"
       // <<< EDIT if your data are stored elsewhere
global MICRO "${ROOT}\GlobalFindexDatabase2025.dta"
global OUT   "${ROOT}\Results"

cap mkdir "${OUT}"
log close _all
log using "${OUT}\DRP_Summary_RunLog.txt", text replace

* ===== 1) Load =====
use "${MICRO}", clear

* ===== 2) Basic checks =====
cap confirm variable codewb
if _rc {
    di as error "ERROR: codewb not found. This do-file expects the SUMMARY dataset."
    log close
    exit 198
}
cap confirm variable group
if _rc {
    di as error "ERROR: group not found."
    log close
    exit 198
}
cap confirm variable group2
if _rc {
    di as error "ERROR: group2 not found."
    log close
    exit 198
}

* ===== 3) Keep Bangladesh + Pakistan =====
keep if inlist(codewb, "BGD", "PAK")

* Year cleanup (this file stores years like 2024.0)
replace year = round(year)

* Use the most recent year (2024) for the main cross-country comparisons
keep if year==2024

* ===== 4) Create percent versions of key outcomes =====
* Digitally enabled account (share)
cap confirm variable dig_acc
if _rc {
    di as error "ERROR: dig_acc not found. Cannot proceed."
    log close
    exit 198
}
gen pct_digacc = 100*dig_acc
label var pct_digacc "Digitally enabled account (%)"

* Any digital payment (share) – in this dataset it is fin11_2a
cap confirm variable fin11_2a
if _rc {
    di as error "ERROR: fin11_2a not found (expected digital payment indicator)."
    di as error "Open the dataset and check which variable represents digital payments."
    log close
    exit 198
}
gen pct_anydigpay = 100*fin11_2a
label var pct_anydigpay "Made/received a digital payment (%)"

* Optional: merchant digital payments (if you want)
cap confirm variable merchant_pay
if !_rc {
    gen pct_merchantpay = 100*merchant_pay
    label var pct_merchantpay "Digital merchant payment (%)"
}

/********************************************************************
 4a) Correlation graphs for digital finance measures (Stata 18)
********************************************************************/
local corrvars pct_digacc pct_anydigpay
cap confirm variable pct_merchantpay
if !_rc local corrvars `corrvars' pct_merchantpay

* Scatterplot with linear fit for the two primary measures
if wordcount("`corrvars'") >= 2 {
    twoway (scatter pct_anydigpay pct_digacc) (lfit pct_anydigpay pct_digacc), ///
        title("Digital payment use vs digitally enabled account (%)") ///
        xtitle("Digitally enabled account (%)") ytitle("Digital payment use (%)")
    graph export "${OUT}\G_Corr_DigPay_vs_DigAcc.png", replace width(2000)
}

* Scatterplot matrix for selected percent measures
if wordcount("`corrvars'") > 2 {
    graph matrix `corrvars', half nodraw name(CorrMatrix, replace) ///
        title("Scatterplot matrix for digital finance measures")
    graph export "${OUT}\G_CorrMatrix_DigitalMeasures.png", replace width(2000)
}

* Correlation table output
quietly correlate `corrvars', means
matrix C = r(C)
matrix list C

* Export correlation matrix to CSV
local rownames : rownames C
svmat double C, names(col)
gen rowname = ""
local i = 1
foreach r of local rownames {
    replace rowname = "`r'" in `i'
    local i = `i' + 1
}
order rowname
export delimited using "${OUT}\T_Correlation_Matrix_2024.csv", replace

save "${OUT}\WORK_BGD_PAK_2024_summary.dta", replace

/********************************************************************
 5) Core comparisons we CAN do with this summary dataset:
    A) laborforce: in vs out (overall adults, not women-only)
    B) gender: women vs men
    C) education: low vs high
********************************************************************/

* ---------- A) LABORFORCE comparisons ----------
preserve
use "${OUT}\WORK_BGD_PAK_2024_summary.dta", clear
keep if group=="laborforce"

* Bar chart: digital account by laborforce & country
graph bar (mean) pct_digacc, over(group2) over(codewb) ///
    title("Digitally enabled account (%) by labor force status (2024)") ///
    ytitle("Percent") legend(pos(6) rows(1))
graph export "${OUT}\G1_Summary_DigAcc_Laborforce_BD_PK.png", replace width(2000)
graph save   "${OUT}\G1_Summary_DigAcc_Laborforce_BD_PK.gph", replace

* Bar chart: any digital payment by laborforce & country
graph bar (mean) pct_anydigpay, over(group2) over(codewb) ///
    title("Digital payment use (%) by labor force status (2024)") ///
    ytitle("Percent") legend(pos(6) rows(1))
graph export "${OUT}\G2_Summary_DigPay_Laborforce_BD_PK.png", replace width(2000)
graph save   "${OUT}\G2_Summary_DigPay_Laborforce_BD_PK.gph", replace

* Compute laborforce gap table (in - out) for both outcomes
gen lf = .
replace lf=1 if group2=="in laborforce"
replace lf=0 if group2=="out of laborforce"
keep codewb lf pct_digacc pct_anydigpay
reshape wide pct_digacc pct_anydigpay, i(codewb) j(lf)
gen gap_digacc   = pct_digacc1 - pct_digacc0
gen gap_anydigpay= pct_anydigpay1 - pct_anydigpay0

export delimited using "${OUT}\T1_Laborforce_Gaps_2024.csv", replace
restore


* ---------- B) GENDER comparisons ----------
preserve
use "${OUT}\WORK_BGD_PAK_2024_summary.dta", clear
keep if group=="gender"

* Bar chart: digital account by gender & country
graph bar (mean) pct_digacc, over(group2) over(codewb) ///
    title("Digitally enabled account (%) by gender (2024)") ///
    ytitle("Percent") legend(pos(6) rows(1))
graph export "${OUT}\G3_Summary_DigAcc_Gender_BD_PK.png", replace width(2000)
graph save   "${OUT}\G3_Summary_DigAcc_Gender_BD_PK.gph", replace

* Bar chart: any digital payment by gender & country
graph bar (mean) pct_anydigpay, over(group2) over(codewb) ///
    title("Digital payment use (%) by gender (2024)") ///
    ytitle("Percent") legend(pos(6) rows(1))
graph export "${OUT}\G4_Summary_DigPay_Gender_BD_PK.png", replace width(2000)
graph save   "${OUT}\G4_Summary_DigPay_Gender_BD_PK.gph", replace

* Compute gender gap table (men - women) for both outcomes
gen is_men = (group2=="men")
keep codewb is_men pct_digacc pct_anydigpay
reshape wide pct_digacc pct_anydigpay, i(codewb) j(is_men)
gen gap_digacc_men_minus_women    = pct_digacc1 - pct_digacc0
gen gap_anydigpay_men_minus_women = pct_anydigpay1 - pct_anydigpay0

export delimited using "${OUT}\T2_Gender_Gaps_2024.csv", replace
restore


* ---------- C) EDUCATION comparisons ----------
preserve
use "${OUT}\WORK_BGD_PAK_2024_summary.dta", clear
keep if group=="education"

* Bar chart: digital account by education & country
graph bar (mean) pct_digacc, over(group2) over(codewb) ///
    title("Digitally enabled account (%) by education (2024)") ///
    ytitle("Percent") legend(pos(6) rows(1))
graph export "${OUT}\G5_Summary_DigAcc_Education_BD_PK.png", replace width(2000)
graph save   "${OUT}\G5_Summary_DigAcc_Education_BD_PK.gph", replace

* Bar chart: any digital payment by education & country
graph bar (mean) pct_anydigpay, over(group2) over(codewb) ///
    title("Digital payment use (%) by education (2024)") ///
    ytitle("Percent") legend(pos(6) rows(1))
graph export "${OUT}\G6_Summary_DigPay_Education_BD_PK.png", replace width(2000)
graph save   "${OUT}\G6_Summary_DigPay_Education_BD_PK.gph", replace

export delimited using "${OUT}\T3_Education_Levels_2024.csv", replace
restore

log close
di as result "DONE. Outputs saved in: ${OUT}"