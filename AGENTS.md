# lifewatt — project conventions

Inherits the playground rules in `../AGENTS.md`. This file states only what is
specific to this package and cannot be recovered from reading the code.

## Red lines

1. **A state, not a ZIP, for price and life expectancy.** No source publishes a
   realised average residential price per ZIP code. `health_measure()` is the
   only ZIP-facing interface, because CDC PLACES publishes by ZCTA. A ZIP-level
   price interface is a regression, not a feature.
2. **Nothing synthetic is labelled observed.** Every modelled row names its
   assumption in `sensitivity_assumption` and its kind in `estimate_type`.
   `life_expectancy()` is never described as a published subnational value.
3. **`delta_le` belongs to the caller.** `le_loss_years` equals the supplied
   `delta_le`; no sourced price-to-mortality elasticity exists, and inventing
   one is forbidden.
4. **The forecast window is declared, not extended.** The shipped fit records
   `fit_as_of` and serves a fixed horizon. A request past the horizon is refused
   by name, never extrapolated.
5. **Shipped data is frozen.** Every value an interface returns is read from
   `inst/extdata/`, and each snapshot is regenerated only by its matching
   `data-raw/` script. A number that cannot be traced to a snapshot does not
   ship.

## The comment rule, made precise

Prose `#` is forbidden in every `.R` file. The single exception is a roxygen
block (`#'`), which compiles into `man/*.Rd` and is documentation source rather
than commentary. A `#!` line is likewise an executable directive, not prose, and
is confined to `hooks/`. `scripts/check.R` enforces exactly this split, so a
defensive comment fails the gate instead of surviving review.

## The gates

`Rscript scripts/check.R` and `Rscript scripts/test.R` must both pass before a
commit. `hooks/pre-commit` runs them in order and `core.hooksPath` points at
`hooks/`, so the gate cannot be bypassed by habit. Because `check.R` also
enforces the documentation budget and the layout, a new `.md` file, an
overgrown `README.md` or a stray absolute path fails the commit rather than
being caught later.

A correction becomes a check, not a paragraph: if an agent gets something wrong
twice, the fix is a new gate in `scripts/check.R`, not a new section here.

## Directory rule

Versioned: source (`R/`, `man/`, `inst/extdata/`, `tests/`, `vignettes/`),
one-off scripts (`data-raw/`, `model_traning/`, the last two excluded from the
built package), and `report/` — the rendered final report and its source, which
is a deliverable rather than a scratch directory. `report/` is excluded from the
tarball: it is published from the repository, not installed with the package.
Research notes and superseded prose go to `_attic/` and are never versioned;
history lives in git, not in a file.

`data-raw/b1_monthly_cache.csv` and `data-raw/price_forecast_fit.rds` are
tracked on purpose: they are the offline inputs the shipped snapshots were
assembled from, so a clean clone can rebuild `inst/extdata/` without network.

## Comments about this file

`AGENTS.md` is a map, not a log. When a statement here stops being true, edit it;
never append a second, newer statement beside the old one. Two conclusions about
the same invariant in one file is a defect the review must catch.
