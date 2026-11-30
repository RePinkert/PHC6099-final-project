
CONF_ROLES <- list(
  fit   = c("2010-01", "2019-12"),
  es    = c("2020-01", "2021-12"),
  cal   = c("2022-01", "2024-12"),
  eval  = c("2025-01", "2025-12")
)

CONF_H <- 5L
CONF_NOMINAL <- 0.90
CONF_ALPHA <- 1 - CONF_NOMINAL

conf_role_of_month <- function(month) {
  r <- rep(NA_character_, length(month))
  for (nm in names(CONF_ROLES)) {
    rng <- CONF_ROLES[[nm]]
    hit <- month >= rng[1] & month <= rng[2]
    r[hit] <- nm
  }
  r
}

conf_protocol <- function(roles = CONF_ROLES, h = CONF_H) {
  stopifnot(is.list(roles), all(c("fit", "es", "cal", "eval") %in% names(roles)))
  spans <- lapply(roles, function(r) c(r[1], r[2]))
  names(spans) <- names(roles)
  for (i in seq_along(spans)) for (j in seq_along(spans)) if (i < j) {
    if (spans[[i]][2] >= spans[[j]][1] && spans[[j]][2] >= spans[[i]][1]) {
      stop(sprintf("conf_protocol: roles '%s' and '%s' overlap (%s..%s vs %s..%s) -- nested data use.",
                   names(spans)[i], names(spans)[j], spans[[i]][1], spans[[i]][2],
                   spans[[j]][1], spans[[j]][2]))
    }
  }
  cal_span <- spans$cal
  cal_years <- as.integer(substr(cal_span[1], 1, 4)):as.integer(substr(cal_span[2], 1, 4))
  folds <- lapply(cal_years, function(y) {
    list(year = y,
         eval_from = sprintf("%04d-01", y), eval_to = sprintf("%04d-12", y),
         ref_from = if (y == cal_years[1]) spans$es[1] else sprintf("%04d-01", cal_years[1]),
         ref_to   = if (y == cal_years[1]) spans$es[2] else sprintf("%04d-12", y - 1L))
  })
  list(spans = spans, folds = folds, h = h, nominal = CONF_NOMINAL, alpha = CONF_ALPHA,
       w4 = c(spans$cal[1], spans$eval[2]))
}

conf_assert_no_nesting <- function(protocol, usage) {
  stopifnot(all(c("target_month", "used_for") %in% names(usage)))
  bad <- character(0)
  for (u in unique(usage$used_for)) {
    sub <- usage[usage$used_for == u, "target_month"]
    for (r in names(protocol$spans)) {
      sp <- protocol$spans[[r]]
      if (u == r) next
      if (any(sub >= sp[1] & sub <= sp[2])) {
        bad <- c(bad, sprintf("target months of role '%s' fall inside role '%s' (%s..%s)",
                               u, r, sp[1], sp[2]))
      }
    }
  }
  if (length(bad)) stop(paste(c("conf_assert_no_nesting: nested data use detected:", bad), collapse = "\n"))
  invisible(TRUE)
}


conf_wis <- function(y, lo, hi, alpha = CONF_ALPHA) {
  width <- hi - lo
  (width +
     (2 / alpha) * pmax(lo - y, 0) +
     (2 / alpha) * pmax(y - hi, 0))
}

conf_conformal_rank <- function(n, p) {
  r <- ceiling((n + 1) * p)
  if (r > n) return(Inf)
  r
}

conf_finite_quantile <- function(x, p) {
  x <- sort(x[is.finite(x)])
  n <- length(x)
  r <- conf_conformal_rank(n, p)
  if (!is.finite(r)) return(NA_real_)
  x[r]
}

conf_coverage <- function(y, lo, hi) mean(y >= lo & y <= hi)

conf_width <- function(lo, hi, scale = 1) mean((hi - lo) / scale)

conf_summary <- function(d, nominal = CONF_NOMINAL) {
  alpha <- 1 - nominal
  rows <- lapply(sort(unique(d$h)), function(h) {
    s <- d[d$h == h, ]
    list(h = h, n = nrow(s),
         coverage = conf_coverage(s$true, s$lo, s$hi),
         coverage_lo = conf_coverage(s$true, s$lo, s$hi),
         wis = mean(conf_wis(s$true, s$lo, s$hi, alpha)),
         width = mean(s$hi - s$lo),
         width_rel = mean((s$hi - s$lo) / s$true),
         bias = mean((s$true - s$pred) / s$pred))
  })
  do.call(rbind, lapply(rows, function(r) as.data.frame(r)))
}

conf_tail_frac <- function(d) {
  out <- do.call(rbind, lapply(sort(unique(d$h)), function(h) {
    s <- d[d$h == h, ]
    data.frame(h = h, below = mean(s$true < s$lo), above = mean(s$true > s$hi),
               n = nrow(s))
  }))
  out
}
