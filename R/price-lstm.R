
.price_lstm_fit <- local({
  cached <- NULL
  function() {
    if (!is.null(cached)) return(cached)
    path <- system.file("extdata", "price_lstm_fit.rds", package = "lifewatt")
    if (!nzchar(path)) {
      stop("LSTM fit not shipped: inst/extdata/price_lstm_fit.rds missing.", call. = FALSE)
    }
    cached <<- readRDS(path)
    cached
  }
})

.price_history_frame <- local({
  cached <- NULL
  function() {
    if (!is.null(cached)) return(cached)
    path <- system.file("extdata", "price_history_slim.csv.gz", package = "lifewatt")
    if (!nzchar(path)) {
      stop("price history not shipped: inst/extdata/price_history_slim.csv.gz missing.",
           call. = FALSE)
    }
    d <- utils::read.csv(path, colClasses = c(state = "character", period = "character",
                                               price = "numeric", imputed = "integer",
                                               data_status = "character"))
    cached <<- d
    d
  }
})

.price_history_wide <- local({
  cached <- NULL
  function() {
    if (!is.null(cached)) return(cached)
    d <- .price_history_frame()
    sts <- sort(unique(d$state))
    pers <- sort(unique(d$period))
    m <- matrix(NA_real_, length(sts), length(pers), dimnames = list(sts, pers))
    m[cbind(match(d$state, sts), match(d$period, pers))] <- d$price
    stopifnot(all(is.finite(m)))
    cached <<- m
    cached
  }
})

.ann_wide <- function(months, source = "eia861_annual_slim") {
  sts <- dimnames(.price_history_wide())[[1]]
  if (identical(source, "eia861_state_annual")) {
    agg <- utils::read.csv(system.file("extdata", "eia861_state_annual.csv.gz", package = "lifewatt"),
                           stringsAsFactors = FALSE)
    agg$wsum <- agg$price; agg$cus <- 1
  } else {
    a <- utils::read.csv(system.file("extdata", "eia861_annual_slim.csv.gz", package = "lifewatt"),
                         stringsAsFactors = FALSE)
    a <- a[a$eiaid != 99999 & is.finite(a$cus) & a$cus > 0, ]
    agg <- stats::aggregate(cbind(wsum = a$price * a$cus, cus = a$cus),
                            by = list(state = a$state, year = a$year), sum, na.rm = TRUE)
  }
  V <- matrix(NA_real_, length(sts), length(months), dimnames = list(sts, months))
  for (i in seq_len(nrow(agg))) {
    si <- match(agg$state[i], sts)
    stamp <- sprintf("%04d-10", agg$year[i] + 1L)
    if (!is.na(si) && stamp %in% months) V[si, match(stamp, months)] <- agg$wsum[i] / agg$cus[i]
  }
  .ffill_age(V)
}

.ann_rel_wide <- function(months, Ph, source = "eia861_state_annual") {
  if (!identical(source, "eia861_state_annual")) {
    stop("relative annual channel needs the state annual table (ann_source = eia861_state_annual).",
         call. = FALSE)
  }
  agg <- utils::read.csv(system.file("extdata", "eia861_state_annual.csv.gz", package = "lifewatt"),
                         stringsAsFactors = FALSE)
  sts <- dimnames(Ph)[[1]]
  V <- matrix(NA_real_, length(sts), length(months), dimnames = list(sts, months))
  for (i in seq_len(nrow(agg))) {
    si <- match(agg$state[i], sts)
    j <- match(sprintf("%04d-10", agg$year[i] + 1L), months)
    if (!is.na(si) && !is.na(j) && j > 12) {
      V[si, j] <- log(agg$price[i] / mean(Ph[si, months[(j - 12):(j - 1)]]))
    }
  }
  .ffill_age(V)
}

.c1_wide <- function(months) {
  c1 <- utils::read.csv(system.file("extdata", "eia112_state_month_slim.csv.gz", package = "lifewatt"),
                        stringsAsFactors = FALSE)
  sts <- dimnames(.price_history_wide())[[1]]
  V <- matrix(NA_real_, length(sts), length(months), dimnames = list(sts, months))
  for (i in seq_len(nrow(c1))) {
    si <- match(c1$state[i], sts)
    if (!is.na(si) && c1$period[i] %in% months) {
      V[si, match(c1$period[i], months)] <- c1$disconnections_per_1k[i]
    }
  }
  .ffill_age(V)
}

.ffill_age <- function(V) {
  n <- ncol(V)
  ff <- t(apply(V, 1, function(x) {
    for (k in seq_along(x)) if (is.na(x[k]) && k > 1) x[k] <- x[k - 1]
    x
  }))
  mask <- ifelse(is.na(ff), 0, 1)
  ff[is.na(ff)] <- 0
  age <- t(apply(V, 1, function(x) {
    last <- NA_real_
    out <- rep(60, length(x))
    for (k in seq_along(x)) {
      if (!is.na(x[k])) last <- k
      if (!is.na(last)) out[k] <- min(k - last, 60)
    }
    out
  }))
  list(value = ff, mask = mask, age = age / 60)
}

.lstm_feature_window <- function(state, origin) {
  fit <- .price_lstm_fit()
  Ph <- .price_history_wide()
  months <- dimnames(Ph)[[2]]
  o <- match(origin, months)
  if (is.na(o)) stop(sprintf("origin %s outside shipped price history.", origin), call. = FALSE)
  idx <- (o - fit$seq_len + 1):o
  if (min(idx) < 1) stop("price history too short for the LSTM input window.", call. = FALSE)
  win_months <- months[idx]
  s <- match(state, dimnames(Ph)[[1]])
  if (is.na(s)) stop(sprintf("state %s outside price history coverage.", state), call. = FALSE)
  p <- Ph[s, ]
  mm <- fit$transforms$price_minmax[[state]]
  zp <- fit$transforms$zpar

  mom <- c(NA_real_, p[-1] / p[-length(p)] - 1)
  rel12 <- rep(NA_real_, length(p))
  for (k in 12:length(p)) rel12[k] <- p[k] / mean(p[(k - 11):k]) - 1
  zz <- function(x, par) {
    x[!is.finite(x)] <- par[1]
    (x - par[1]) / par[2]
  }
  src <- fit$transforms$ann_source
  if (is.null(src)) src <- "eia861_annual_slim"
  ann <- if ("ann_mm" %in% fit$chan_names) .ann_wide(months, src) else .ann_rel_wide(months, Ph, src)
  ann_mm <- function() {
    ann_rng <- fit$transforms$ann_rng
    if (is.null(rownames(ann_rng))) {
      stop("LSTM fit corrupt: transforms$ann_rng lacks state rownames.", call. = FALSE)
    }
    rng <- ann_rng[state, ]
    x <- 2 * (ann$value[s, ] - rng[1]) / (rng[2] - rng[1]) - 1
    x[ann$mask[s, ] == 0] <- 0
    x[idx]
  }
  ann_rel_z <- function() {
    x <- (ann$value[s, ] - zp$ann_rel[1]) / zp$ann_rel[2]
    x[ann$mask[s, ] == 0] <- 0
    x[idx]
  }

  mon <- as.integer(substr(win_months, 6, 7))
  ch <- list(
    price_mm = function() 2 * (p[idx] - mm$min) / (mm$max - mm$min) - 1,
    lrel12_z = function() {
      x <- rep(NA_real_, length(p))
      for (k in 12:length(p)) x[k] <- log(p[k] / mean(p[(k - 11):k]))
      zz(x, zp$lrel12)[idx]
    },
    mom_z = function() zz(mom, zp$mom)[idx],
    rel12_z = function() zz(rel12, zp$rel12)[idx],
    sin12 = function() sin(2 * pi * mon / 12),
    cos12 = function() cos(2 * pi * mon / 12),
    ann_mm = ann_mm,
    ann_rel_z = ann_rel_z,
    ann_mask = function() ann$mask[s, idx],
    ann_age = function() ann$age[s, idx],
    c1_z = function() { v <- c1v()$value[s, ]; z <- zz(v, zp$c1); z[c1v()$mask[s, ] == 0] <- 0; z[idx] },
    c1_mask = function() c1v()$mask[s, idx],
    c1_age = function() c1v()$age[s, idx]
  )
  c1_cache <- NULL
  c1v <- function() { if (is.null(c1_cache)) c1_cache <<- .c1_wide(months); c1_cache }
  nm <- fit$chan_names
  if (length(nm) != fit$n_chan || !all(nm %in% names(ch))) {
    stop("LSTM fit corrupt: chan_names do not match the known feature channels.", call. = FALSE)
  }
  w <- vapply(nm, function(k) ch[[k]](), numeric(fit$seq_len))
  dimnames(w) <- NULL
  w
}

.lstm_sigmoid <- function(x) 1 / (1 + exp(-x))

.lstm_forward_norm <- function(X) {
  fit <- .price_lstm_fit()
  W <- fit$weights
  hs <- fit$n_hidden
  n <- dim(X)[1]
  Hm <- matrix(0, n, hs)
  Cm <- matrix(0, n, hs)
  for (t in seq_len(dim(X)[2])) {
    xt <- matrix(X[, t, ], nrow = n, ncol = dim(X)[3])
    gates <- xt %*% t(W$w_ih) +
      matrix(W$b_ih, n, 4 * hs, byrow = TRUE) +
      Hm %*% t(W$w_hh) + matrix(W$b_hh, n, 4 * hs, byrow = TRUE)
    i <- .lstm_sigmoid(gates[, 1:hs, drop = FALSE])
    f <- .lstm_sigmoid(gates[, (hs + 1):(2 * hs), drop = FALSE])
    g <- pmax(gates[, (2 * hs + 1):(3 * hs), drop = FALSE], 0)
    o <- .lstm_sigmoid(gates[, (3 * hs + 1):(4 * hs), drop = FALSE])
    Cm <- f * Cm + i * g
    Hm <- o * pmax(Cm, 0)
  }
  sweep(Hm %*% t(W$w_out), 2, W$b_out, "+")
}

.lstm_denorm <- function(y_norm, state, origin = NULL) {
  fit <- .price_lstm_fit()
  tt <- fit$transforms$target
  if (!is.null(tt) && identical(tt$type, "logratio")) {
    if (is.null(origin)) stop("logratio LSTM fit: .lstm_denorm() needs the origin month.", call. = FALSE)
    p0 <- .price_history_wide()[state, origin]
    h <- seq_along(y_norm)
    return(p0 * exp(tt$mu[h] + tt$sd[h] * y_norm))
  }
  mm <- fit$transforms$price_minmax[[state]]
  (y_norm + 1) / 2 * (mm$max - mm$min) + mm$min
}

.lstm_month_h <- function(period) {
  y <- as.integer(substr(period, 1, 4)); m <- as.integer(substr(period, 6, 7))
  (y - 2026L) * 12L + (m - 7L)
}

.lstm_predict <- function(state, period) {
  if (length(state) != length(period)) {
    stop("state and period must be aligned vectors.", call. = FALSE)
  }
  state <- as.character(state)
  period <- vapply(as.character(period), .month_key, character(1), USE.NAMES = FALSE)
  fit <- .price_lstm_fit()
  h <- vapply(period, .lstm_month_h, integer(1), USE.NAMES = FALSE)
  if (any(h < 1L | h > fit$h_max)) {
    stop(sprintf(
      "LSTM forecast covers %s only (fit_as_of = %s, horizons 1..%d); got %s.",
      fit$forecast_window, fit$fit_as_of, fit$h_max,
      paste(unique(period[h < 1L | h > fit$h_max]), collapse = ", ")
    ), call. = FALSE)
  }
  miss <- setdiff(unique(state), dimnames(.price_history_wide())[[1]])
  if (length(miss)) {
    stop(sprintf("State(s) outside the LSTM fit coverage: %s.", paste(miss, collapse = ", ")),
         call. = FALSE)
  }
  iv <- fit$intervals
  out <- lapply(unique(state), function(s) {
    w <- .lstm_feature_window(s, fit$fit_as_of)
    yn <- .lstm_forward_norm(array(w, c(1, dim(w)[1], dim(w)[2])))
    pr_all <- .lstm_denorm(yn[1, ], s, fit$fit_as_of)
    k <- which(state == s)
    hh <- h[k]
    data.frame(
      state = s, period = period[k], h = hh,
      price = pr_all[hh],
      .sd = pr_all[hh] * iv$abs_q85[hh] / stats::qnorm(0.925),
      q_lo = pr_all[hh] * (1 + iv$r_q05[hh]),
      q_hi = pr_all[hh] * (1 + iv$r_q95[hh]),
      stringsAsFactors = FALSE, row.names = NULL
    )
  })
  res <- do.call(rbind, out)
  res <- res[match(paste(state, period), paste(res$state, res$period)), , drop = FALSE]
  row.names(res) <- NULL
  res
}

.interval_basis <- function() {
  f <- .price_lstm_fit()
  cal <- as.numeric(f$coverage$calib_in_sample)
  tr  <- as.numeric(f$coverage$transfer_early_window)
  sprintf(paste0(
    "nominal 85%% interval: abs_q85 band (|relative residual| <= abs_q85[h]); marginal, single horizon -- NOT joint over h=1..5; ",
    "calibration window %s; coverage in-sample %.3f-%.3f, transfer window %.3f-%.3f; frozen fit seed %s; ",
    "seed-to-seed variation was measured during development and is not included in this band; ",
    "the forecast centre has run LOW in calibration (median truth/forecast - 1 = %s at h=1..5), ",
    "and the band is symmetric around the uncorrected forecast"),
    f$calib_window, min(cal), max(cal), min(tr), max(tr), f$seed,
    paste(sprintf("%+.1f%%", 100 * f$intervals$r_q50), collapse = ", "))
}
