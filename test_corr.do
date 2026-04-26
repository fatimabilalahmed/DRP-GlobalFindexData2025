use "GlobalFindexDatabase2025.dta", clear
keep if inlist(codewb, "BGD", "PAK")
gen pct_digacc = 100*dig_acc
gen pct_anydigpay = 100*fin11_2a
keep if inlist(group, "laborforce", "gender", "education")
keep pct_digacc pct_anydigpay
correlate pct_digacc pct_anydigpay
matrix C = r(C)
di C[1,1]
di C[1,2]
di C[2,1]
di C[2,2]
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
export delimited using "Results\Correlation_Matrix_Summary_BGD_PAK.csv", replace
log close