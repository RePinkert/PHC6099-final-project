
.annual_slim <- local({
  m <- NULL
  function() {
    if (is.null(m)) {
      path <- system.file("extdata", "eia861_annual_slim.csv.gz", package = "lifewatt")
      if (!nzchar(path)) {
        stop("EIA-861 annual slim not shipped: inst/extdata/eia861_annual_slim.csv.gz missing.", call. = FALSE)
      }
      m <<- utils::read.csv(path, colClasses = c(eiaid = "character"))
    }
    m
  }
})

.annual_years <- function() sort(unique(.annual_slim()$year))

.range_customer_floor <- 100L

.state_utility_rows <- function(state, year) {
  slim <- .annual_slim()
  s <- slim[slim$year == year & slim$state == state & slim$eiaid != "99999" &
              is.finite(slim$price) & slim$price > 0, ]
  s[is.finite(s$cus) & s$cus > 0, ]
}

.state_annual_price <- function(state, year) {
  state <- .state_code(state)
  if (length(year) != 1L) stop("year expects exactly one integer year.", call. = FALSE)
  y_num <- suppressWarnings(as.numeric(year))
  if (!is.finite(y_num) || y_num != trunc(y_num)) {
    stop(sprintf("year expects a whole year such as 2024 (got %s).", format(year)), call. = FALSE)
  }
  year <- as.integer(y_num)
  avail <- .annual_years()
  if (!year %in% avail) {
    hint <- if (year >= 2010L && year <= max(avail)) sprintf(paste0(
      " The state annual price alone is available as price_features(\"%s\", period = \"%d-01\")$annual_price."),
      state, year) else ""
    stop(sprintf(
      "No utility-level EIA-861 annual price for %d (available: %s; only final EIA releases are shipped, so not 2026).%s Monthly prices back to 2010 are in price_features().",
      year, paste(avail, collapse = "/"), hint), call. = FALSE)
  }
  s <- .state_utility_rows(state, year)
  if (nrow(s) == 0L) {
    stop(sprintf("No priced EIA-861 utility in %s for %d.", state, year), call. = FALSE)
  }
  r <- s[s$cus >= .range_customer_floor, ]
  if (nrow(r) == 0L) r <- s
  data.frame(
    state = state,
    year = year,
    price = stats::weighted.mean(s$price, s$cus),
    price_min = min(r$price),
    price_max = max(r$price),
    n_utility = nrow(s),
    n_utility_in_range = nrow(r),
    unit = "cents/kWh",
    regime = "observed",
    provisional = FALSE,
    weight_scheme = "residential customers, utility system-wide in the state",
    source = "EIA-861 annual (Bundled/Part A, O-preferring; inst/extdata slim)",
    level = "state",
    degraded_from = NA_character_,
    mapping_vintage = NA_character_,
    confidence_tier = .confidence_tier("B"),
    stringsAsFactors = FALSE,
    row.names = NULL
  )
}
