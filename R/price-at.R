
.month_key <- function(time, arg = "time") {
  if (length(time) != 1L) stop(sprintf("%s expects exactly one month.", arg), call. = FALSE)
  if (is.na(time)) stop(sprintf("%s is NA; a month such as '2026-07' is required.", arg), call. = FALSE)
  if (inherits(time, "Date")) {
    t <- format(time, "%Y-%m")
  } else {
    t <- as.character(time)
    if (grepl("^[0-9]{4}[/-][0-9]{1,2}$", t)) {
      t <- paste0(substr(t, 1L, 4L), "-", sprintf("%02d", as.integer(gsub("[^0-9]", "", substr(t, 6L, nchar(t))))))
    }
  }
  if (!grepl("^[0-9]{4}-[0-9]{2}$", t)) {
    stop(sprintf("Invalid %s: %s (expects a month such as '2026-07', '2026/7' or a Date).", arg, time),
         call. = FALSE)
  }
  m <- as.integer(substr(t, 6L, 7L))
  if (m < 1L || m > 12L) {
    stop(sprintf("Invalid month: %s.", t), call. = FALSE)
  }
  t
}

.price_at <- function(state, time) {
  fit <- .price_fit()
  state <- .state_code(state)
  period <- .month_key(time)
  cutoff <- fit$fit_as_of
  if (period > "2026-12") {
    stop(sprintf(paste0("time %s is outside the supported window (2023-01..2026-12): ",
                        "observed prices run to %s and the forecast covers the 5 months after it. ",
                        "For monthly history back to 2010 use price_features() or lag_matrix()."), period, cutoff),
         call. = FALSE)
  }
  spread <- .within_state_spread(state, as.integer(substr(period, 1L, 4L)))
  if (period > cutoff) {
    pr <- .lstm_predict(state, period)
    half <- pr$.sd * stats::qnorm(0.925)
    return(data.frame(
      state = state,
      period = period,
      price = pr$price,
      unit = "cents/kWh",
      price_sd = pr$.sd,
      price_lo = pmax(0, pr$price - half),
      price_hi = pr$price + half,
      price_interval_level = 0.85,
      price_interval_basis = .interval_basis(),
      regime = "predicted",
      provisional = NA,
      fit_as_of = cutoff,
      source = "LSTM price forecast (multi-horizon h=1..5; relative-residual horizon intervals, calibration window 2026-02..2026-07)",
      level = "state",
      degraded_from = NA_character_,
      mapping_vintage = NA_character_,
      within_state_sd = spread$sd,
      n_utility = spread$n_utility,
      n_utility_year = spread$year,
      confidence_tier = .confidence_tier("C"),
      stringsAsFactors = FALSE,
      row.names = NULL
    ))
  }
  d <- .monthly_cache()
  row <- d[d$state == state & d$period == period, ]
  if (nrow(row) == 0L) {
    stop(sprintf(paste0("no monthly price for %s at %s in this view (observed window 2023-01 -> %s). ",
                        "For monthly history back to 2010 use price_features() or lag_matrix()."),
                 state, period, cutoff), call. = FALSE)
  }
  if (!is.finite(row$price) || row$price <= 0) {
    stop(sprintf("B1 cache price invalid for %s at %s; refusing to build evidence on it.",
                 state, period), call. = FALSE)
  }
  data.frame(
    state = state,
    period = period,
    price = row$price,
    unit = "cents/kWh",
    price_sd = NA_real_,
    price_lo = NA_real_,
    price_hi = NA_real_,
    price_interval_level = NA_real_,
    price_interval_basis = NA_character_,
    regime = "observed",
    provisional = row$data_status == "Preliminary",
    fit_as_of = NA_character_,
    source = "EIA retail-sales monthly (B1; inst/extdata cache)",
    level = "state",
    degraded_from = NA_character_,
    mapping_vintage = NA_character_,
    within_state_sd = spread$sd,
    n_utility = spread$n_utility,
    n_utility_year = spread$year,
    confidence_tier = .confidence_tier("B"),
    stringsAsFactors = FALSE,
    row.names = NULL
  )
}
