# lifewatt

`lifewatt` answers environmental-justice questions about a US place at the
granularity each source actually publishes.

- **By state** — residential electricity price (observed annual and monthly,
  plus a forecast beyond the observed window), year-over-year and
  month-over-month trends, plain-language price features, a bill-based household
  price estimate, and two life-expectancy views: a declared loss sensitivity and
  a synthetic state estimate.
- **By ZCTA** — CDC PLACES adult health prevalence for the ZCTA that matches a
  ZIP code.

No source publishes a realised average residential price per ZIP, so the price
and life-expectancy interfaces take a state and refuse a ZIP by name.
`health_measure()` is the only ZIP-facing function.

## Install

```r
devtools::install_github("RePinkert/PHC6099-final-project", ref = "develop")
```

## Run it

```r
library(lifewatt)

electricity_price("FL", year = 2024)
electricity_price_trend("FL", period = "yoy")
price_features("FL")
lag_matrix(c("FL", "NC"), lags = 0:6)
my_electricity("FL", bill = 180, usage = 1200, time = "2026-12")
expected_life_loss("FL", "2026-09", delta_le = 0.01)
life_expectancy("FL")
life_expectancy_trend("FL", period = "qoq")
health_measure("32601")
```

## Test it

From the project root, no internet needed:

```
git config core.hooksPath hooks
Rscript scripts/check.R
Rscript scripts/test.R
```

The first line installs the pre-commit gate; git does not carry that setting
through a clone, so it is the one setup step a fresh copy needs. After it,
`hooks/pre-commit` runs both gates in order and a broken commit never lands.

`check.R` is the static gate: prose comments, documentation confinement and
budget, layout, credentials, exported-but-undocumented functions, build
artifacts. `test.R` installs nothing and runs the suite against the source tree;
both exit non-zero on any failure.

## Directory

```
R/               package source, one file per layer
man/             help pages compiled from roxygen blocks in R/
inst/extdata/    shipped snapshots every interface reads
tests/testthat/  the suite, with fixtures and one console snapshot
vignettes/       the rendered walkthrough
data-raw/        one-off assembly scripts for inst/extdata (not shipped)
model_traning/   fit diagnostics and ledgers (not shipped)
scripts/         check.R and test.R, the two gates
hooks/           pre-commit
report/          the rendered final report and the Rmd it was built from
```

## Exports

Nine functions: `electricity_price()`, `electricity_price_trend()`,
`my_electricity()`, `price_features()`, `lag_matrix()`, `expected_life_loss()`,
`life_expectancy()`, `life_expectancy_trend()`, `health_measure()`.

Every data row carries provenance columns (`source`, `level`, `degraded_from`,
`mapping_vintage`, `provisional`) and, where an assumption is declared,
`sensitivity_assumption`. Modelled rows say so in `estimate_type`; nothing
synthetic is presented as observed.
