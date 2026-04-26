/********************************************************************
 DRP DO-FILE
 Women's employment & digital financial inclusion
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

global LOGFILE "${OUT}\DRP_Pipeline_RunLog.txt"
cap mkdir "${OUT}"
log close _all
log using "${LOGFILE}", text replace

* ===== 1) Load =====
use "${MICRO}", clear

* Identify dataset type
local is_microdata 0
cap confirm variable emp_in
if !_rc local is_microdata 1
cap confirm variable dig_account
if !_rc local is_microdata 1
cap confirm variable anydigpayment
if !_rc local is_microdata 1
cap confirm variable wgt
if !_rc local is_microdata 1

local is_summary 0
cap confirm variable group
if !_rc local is_summary 1
cap confirm variable group2
if !_rc local is_summary 1
cap confirm variable fin11_2a
if !_rc local is_summary 1

if `is_microdata' {
    di as txt "NOTE: Running microdata pipeline."

    cap confirm variable codewb
    if _rc {
        di as error "ERROR: codewb not found in microdata."
        log close
        exit 198
    }
    keep if inlist(codewb, "BGD", "PAK")

    cap confirm variable year
    if !_rc {
        replace year = round(year)
        keep if year==2024
    }

    local womenvar ""
    cap confirm variable female
    if !_rc local womenvar female
    cap confirm variable sex
    if !_rc if "`womenvar'"=="" local womenvar sex
    cap confirm variable gender
    if !_rc if "`womenvar'"=="" local womenvar gender

    if "`womenvar'"=="" {
        di as error "ERROR: no female/sex/gender variable found in microdata."
        log close
        exit 198
    }

    capture confirm numeric variable `womenvar'
    if !_rc {
        if "`womenvar'"=="female" {
            keep if `womenvar'==1
        }
        else if "`womenvar'"=="sex" {
            keep if `womenvar'==2
        }
        else {
            keep if `womenvar'==2
        }
    }
    else {
        keep if lower(trim(`womenvar'))=="female" | lower(trim(`womenvar'))=="woman" | lower(trim(`womenvar'))=="f"
    }

    foreach v in emp_in dig_account anydigpayment age wgt educ education {
        cap confirm numeric variable `v'
        if !_rc quietly replace `v' = . if inlist(`v', 8, 9, 98, 99, 998, 999)
    }

    gen byte employed = .
    replace employed = 1 if emp_in==1
    replace employed = 0 if emp_in==2
    label define employed_lbl 0 "Out of labor force" 1 "In labor force"
    label values employed employed_lbl

    gen byte y_digacc = .
    cap confirm numeric variable dig_account
    if !_rc {
        replace y_digacc = 1 if dig_account==1
        replace y_digacc = 0 if dig_account==0
    }
    else {
        replace y_digacc = 1 if lower(trim(dig_account))=="1"
        replace y_digacc = 0 if lower(trim(dig_account))=="0"
    }
    label var y_digacc "Digital account"

    gen byte y_digpay = .
    cap confirm numeric variable anydigpayment
    if !_rc {
        replace y_digpay = 1 if anydigpayment==1
        replace y_digpay = 0 if anydigpayment==0
    }
    else {
        replace y_digpay = 1 if lower(trim(anydigpayment))=="1"
        replace y_digpay = 0 if lower(trim(anydigpayment))=="0"
    }
    label var y_digpay "Digital payment"

    gen double agesq = age^2
    label var agesq "Age squared"

    cap confirm variable wgt
    if _rc {
        di as error "ERROR: sampling weight variable wgt not found."
        log close
        exit 198
    }
    svyset [pweight=wgt]

    // Correlation matrix
    preserve
    keep if inlist(codewb, "BGD", "PAK")
    local vars "y_digacc y_digpay employed age"
    cap confirm variable educ
    if !_rc local vars "`vars' educ"
    cap confirm variable education
    if !_rc & "`vars'" != "y_digacc y_digpay employed age educ" local vars "`vars' education"
    quietly correlate `vars' [pweight=wgt]
    matrix C = r(C)
    matrix rownames C = `vars'
    matrix colnames C = `vars'
    // Export correlation matrix to CSV
    putexcel set "${OUT}\Correlation_Matrix_BGD_PAK.csv", replace
    putexcel A1 = "Variable"
    local i = 2
    foreach v of local vars {
        putexcel A`i' = "`v'"
        local i = `i' + 1
    }
    local row = 2
    foreach v1 of local vars {
        putexcel B`row' = "`v1'"
        local col = 3
        foreach v2 of local vars {
            local val = C[rownumb(C,"`v1'"), colnumb(C,"`v2'")]
            putexcel `col'`row' = `val'
            local col = `col' + 1
        }
        local row = `row' + 1
    }

    // Correlation matrix graph
    graph matrix `vars' [pweight=wgt], ///
        title("Correlation Matrix of Key Variables", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        scheme(s1color) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G_Correlation_Matrix_BGD_PAK.png", replace width(2500) height(2000)
    graph save   "${OUT}\G_Correlation_Matrix_BGD_PAK.gph", replace

    restore

    tempfile descriptives
    postfile desc str3 country str8 outcome byte employed double pct double se double ll double ul using "`descriptives'", replace
    foreach country in BGD PAK {
        foreach outcome in y_digacc y_digpay {
            preserve
            keep if codewb=="`country'"
            keep if !missing(employed)
            quietly svy: mean `outcome', over(employed)
            matrix R = r(table)
            local mean0 = R[1,1]
            local se0   = R[2,1]
            local ll0   = R[5,1]
            local ul0   = R[6,1]
            local mean1 = R[1,2]
            local se1   = R[2,2]
            local ll1   = R[5,2]
            local ul1   = R[6,2]
            post desc ("`country'") ("`outcome'") 0 (`mean0'*100) (`se0'*100) (`ll0'*100) (`ul0'*100)
            post desc ("`country'") ("`outcome'") 1 (`mean1'*100) (`se1'*100) (`ll1'*100) (`ul1'*100)
            restore
        }
    }
    postclose desc
    use "`descriptives'", clear
    gen str20 outcome_lab = cond(outcome=="y_digacc","Digital account","Digital payment")
    export delimited using "${OUT}\T_Descriptives_Weighted_By_Employed.csv", replace

    preserve
    keep if outcome=="y_digacc"
    graph bar (asis) pct, over(employed) over(country) ///
        title("Digital Account Ownership by Employment Status", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(navy%70)) bar(2, bcolor(blue%70)) ///
        legend(pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(black)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G_DigAcc_By_Employed_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G_DigAcc_By_Employed_BD_PK.gph", replace
    restore

    preserve
    keep if outcome=="y_digpay"
    graph bar (asis) pct, over(employed) over(country) ///
        title("Digital Payment Use by Employment Status", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(orange%70)) bar(2, bcolor(red%70)) ///
        legend(pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(black)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G_DigPay_By_Employed_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G_DigPay_By_Employed_BD_PK.gph", replace
    restore

    local controls ""
    cap confirm variable age
    if !_rc local controls "`controls' age"
    cap confirm variable agesq
    if !_rc local controls "`controls' agesq"
    cap confirm variable educ
    if !_rc local controls "`controls' i.educ"
    else {
        cap confirm variable education
        if !_rc local controls "`controls' i.education"
    }

    tempfile margins
    postfile me str3 country str8 outcome double ame double se double ll double ul double p using "`margins'", replace
    foreach country in BGD PAK {
        foreach outcome in y_digacc y_digpay {
            preserve
            keep if codewb=="`country'"
            quietly svy: logit `outcome' employed `controls'
            quietly margins, dydx(employed)
            matrix M = r(table)
            local ame = M[1,1]
            local se  = M[2,1]
            local ll  = M[5,1]
            local ul  = M[6,1]
            local p   = M[4,1]
            post me ("`country'") ("`outcome'") `ame' `se' `ll' `ul' `p'
            restore
        }
    }
    postclose me
    use "`margins'", clear
    gen str20 outcome_lab = cond(outcome=="y_digacc","Digital account","Digital payment")
    export delimited using "${OUT}\T_MarginalEffects_Employed.csv", replace

    graph bar (asis) ame, over(country) over(outcome_lab) ///
        yline(0, lpattern(dash)) ///
        title("Average Marginal Effects of Employment on Digital Outcomes", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Average Marginal Effect", size(medium)) ///
        bar(1, bcolor(gs14)) bar(2, bcolor(gs10)) ///
        legend(pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.3f) size(small) color(black)) ///
        ylabel(, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G_AME_Employed_Outcomes.png", replace width(2500) height(1500)
    graph save   "${OUT}\G_AME_Employed_Outcomes.gph", replace

    preserve
    keep if codewb=="PAK"
    local educvar ""
    cap confirm variable educ
    if !_rc local educvar educ
    cap confirm variable education
    if !_rc if "`educvar'"=="" local educvar education
    if "`educvar'"=="" {
        di as error "ERROR: neither educ nor education variable found for Pakistan extension."
    }
    else {
        quietly svy: logit y_digpay c.employed##i.`educvar' `controls'
        quietly margins `educvar', dydx(employed)
        marginsplot, xdimension(`educvar') ///
            title("AME of Employment on Digital Payment by Education Level", size(large)) ///
            subtitle("Pakistan, 2024 Global Findex Data", size(medium)) ///
            ytitle("Average Marginal Effect of Employment", size(medium)) ///
            xtitle("Education Level", size(medium)) ///
            name(PK_Extension, replace) ///
            scheme(s1color) ///
            note("Source: World Bank Global Findex 2024", size(small))
        graph export "${OUT}\G_PAK_Employed_By_Education.png", replace width(2500) height(1500)
        graph save   "${OUT}\G_PAK_Employed_By_Education.gph", replace
    }
    restore
}
else if `is_summary' {
    di as txt "NOTE: Running summary dataset pipeline."

    keep if inlist(codewb, "BGD", "PAK")
    cap confirm variable year
    if !_rc {
        replace year = round(year)
        keep if year==2024
    }

    cap confirm variable dig_acc
    if _rc {
        di as error "ERROR: dig_acc not found in summary dataset."
        log close
        exit 198
    }
    cap confirm variable fin11_2a
    if _rc {
        di as error "ERROR: fin11_2a not found in summary dataset."
        log close
        exit 198
    }

    gen pct_digacc = 100*dig_acc
    label var pct_digacc "Digitally enabled account (%)"
    gen pct_anydigpay = 100*fin11_2a
    label var pct_anydigpay "Made/received a digital payment (%)"

    cap confirm variable merchant_pay
    if !_rc {
        gen pct_merchantpay = 100*merchant_pay
        label var pct_merchantpay "Digital merchant payment (%)"
    }

    save "${OUT}\WORK_BGD_PAK_2024_summary.dta", replace

    // Correlation matrix for summary data
    preserve
    keep if inlist(group, "laborforce", "gender", "education")
    keep codewb group group2 pct_digacc pct_anydigpay
    quietly correlate pct_digacc pct_anydigpay
    matrix C = r(C)
    // Export correlation matrix to CSV
    clear
    set obs 2
    gen variable = ""
    replace variable = "pct_digacc" in 1
    replace variable = "pct_anydigpay" in 2
    gen pct_digacc = .
    gen pct_anydigpay = .
    replace pct_digacc = C[1,1] in 1
    replace pct_digacc = C[2,1] in 2
    replace pct_anydigpay = C[1,2] in 1
    replace pct_anydigpay = C[2,2] in 2
    export delimited using "${OUT}\Correlation_Matrix_Summary_BGD_PAK.csv", replace

    // Correlation scatter plot
    graph twoway scatter pct_anydigpay pct_digacc, ///
        title("Correlation: Digital Account vs Payment Use", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Digital Payment Use (%)", size(medium)) ///
        xtitle("Digital Account Ownership (%)", size(medium)) ///
        mcolor(navy%70) msize(medium) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph save   "${OUT}\G_Correlation_Summary_BGD_PAK.gph", replace
    graph export "${OUT}\G_Correlation_Summary_BGD_PAK.png", replace
    restore

    preserve
    keep if group=="laborforce"
    graph bar (mean) pct_digacc, over(group2, gap(30)) over(codewb, gap(60)) ///
        title("Digital Account Ownership by Labor Force Status", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(navy%70)) bar(2, bcolor(orange%70)) ///
        legend(label(1 "Out of Labor Force") label(2 "In Labor Force") pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(white)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G1_Summary_DigAcc_Laborforce_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G1_Summary_DigAcc_Laborforce_BD_PK.gph", replace

    graph bar (mean) pct_anydigpay, over(group2, gap(30)) over(codewb, gap(60)) ///
        title("Digital Payment Use by Labor Force Status", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(navy%70)) bar(2, bcolor(orange%70)) ///
        legend(label(1 "Out of Labor Force") label(2 "In Labor Force") pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(white)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G2_Summary_DigPay_Laborforce_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G2_Summary_DigPay_Laborforce_BD_PK.gph", replace


    gen lf = .
    replace lf=1 if group2=="in laborforce"
    replace lf=0 if group2=="out of laborforce"
    keep codewb lf pct_digacc pct_anydigpay
    reshape wide pct_digacc pct_anydigpay, i(codewb) j(lf)
    gen gap_digacc   = pct_digacc1 - pct_digacc0
    gen gap_anydigpay= pct_anydigpay1 - pct_anydigpay0
    export delimited using "${OUT}\T1_Laborforce_Gaps_2024.csv", replace
    restore

    preserve
    keep if group=="gender"
    graph bar (mean) pct_digacc, over(group2, gap(30)) over(codewb, gap(60)) ///
        title("Digital Account Ownership by Gender", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(purple%70)) bar(2, bcolor(green%70)) ///
        legend(label(1 "Women") label(2 "Men") pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(white)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G3_Summary_DigAcc_Gender_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G3_Summary_DigAcc_Gender_BD_PK.gph", replace

    graph bar (mean) pct_anydigpay, over(group2, gap(30)) over(codewb, gap(60)) ///
        title("Digital Payment Use by Gender", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(purple%70)) bar(2, bcolor(green%70)) ///
        legend(label(1 "Women") label(2 "Men") pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(white)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G4_Summary_DigPay_Gender_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G4_Summary_DigPay_Gender_BD_PK.gph", replace


    gen is_men = (group2=="men")
    keep codewb is_men pct_digacc pct_anydigpay
    reshape wide pct_digacc pct_anydigpay, i(codewb) j(is_men)
    gen gap_digacc_men_minus_women    = pct_digacc1 - pct_digacc0
    gen gap_anydigpay_men_minus_women = pct_anydigpay1 - pct_anydigpay0
    export delimited using "${OUT}\T2_Gender_Gaps_2024.csv", replace
    restore

    preserve
    keep if group=="education"
    graph bar (mean) pct_digacc, over(group2, gap(20) label(angle(45) labsize(medium))) over(codewb, gap(60)) ///
        title("Digital Account Ownership by Education Level", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(blue%70)) bar(2, bcolor(red%70)) bar(3, bcolor(yellow%70)) ///
        legend(pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(black)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G5_Summary_DigAcc_Education_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G5_Summary_DigAcc_Education_BD_PK.gph", replace

    graph bar (mean) pct_anydigpay, over(group2, gap(20) label(angle(45) labsize(medium))) over(codewb, gap(60)) ///
        title("Digital Payment Use by Education Level", size(large)) ///
        subtitle("Bangladesh and Pakistan, 2024 Global Findex Data", size(medium)) ///
        ytitle("Percentage (%)", size(medium)) ///
        bar(1, bcolor(blue%70)) bar(2, bcolor(red%70)) bar(3, bcolor(yellow%70)) ///
        legend(pos(6) rows(1) size(medium)) ///
        blabel(bar, format(%4.1f) size(small) color(black)) ///
        ylabel(0(20)100, angle(0) labsize(medium)) ///
        scheme(s1color) ///
        margin(small) ///
        note("Source: World Bank Global Findex 2024", size(small))
    graph export "${OUT}\G6_Summary_DigPay_Education_BD_PK.png", replace width(2500) height(1500)
    graph save   "${OUT}\G6_Summary_DigPay_Education_BD_PK.gph", replace


    export delimited using "${OUT}\T3_Education_Levels_2024.csv", replace
    restore
}
else {
    di as error "ERROR: Could not identify data type. Neither microdata nor summary structure was detected."
    log close
    exit 198
}

log close
di as result "DONE. Outputs saved in: ${OUT}"
