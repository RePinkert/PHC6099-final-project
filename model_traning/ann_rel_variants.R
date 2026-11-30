
ann_rel_variant <- function(P, root = ".", variant = "filed", release_month = 10L) {
  n <- ncol(P)
  ann <- matrix(NA_real_, length(STATES), n, dimnames = list(STATES, MONTHS))

  if (identical(variant, "filed")) {
    agg <- utils::read.csv(file.path(root, "inst", "extdata", "eia861_state_annual.csv.gz"),
                           stringsAsFactors = FALSE)
    for (i in seq_len(nrow(agg))) {
      si <- match(agg$state[i], STATES)
      j <- match(sprintf("%04d-%02d", agg$year[i] + 1L, release_month), MONTHS)
      if (!is.na(si) && !is.na(j) && j > 12) ann[si, j] <- log(agg$price[i] / mean(P[si, (j - 12):(j - 1)]))
    }
    rel <- ann
  } else if (variant %in% c("panel_mean", "panel_mean_early")) {
    rel_month <- if (identical(variant, "panel_mean_early")) 1L else release_month
    yrs <- unique(substr(MONTHS, 1, 4))
    for (y in yrs) {
      cols <- which(substr(MONTHS, 1, 4) == y)
      if (length(cols) < 12L) next
      yv <- rowMeans(P[, cols, drop = FALSE])
      j <- match(sprintf("%04d-%02d", as.integer(y) + 1L, rel_month), MONTHS)
      if (is.na(j) || j <= 12) next
      ann[, j] <- log(yv / rowMeans(P[, (j - 12):(j - 1), drop = FALSE]))
    }
    rel <- ann
  } else if (identical(variant, "workbook_revsal")) {
    fp <- file.path("model_traning", "candidates", "truth_eia861m_monthly.csv")
    if (!file.exists(fp)) {
      stop("workbook_revsal needs model_traning/candidates/truth_eia861m_monthly.csv; run model_traning/fetch_eia861m.R first.", call. = FALSE)
    }
    tr <- utils::read.csv(fp, stringsAsFactors = FALSE)
    tr$year <- substr(tr$period, 1, 4)
    g <- aggregate(cbind(rev, sal) ~ state + year, tr, sum)
    g$price <- 100 * g$rev / g$sal
    g <- g[is.finite(g$price) & g$price > 0, ]
    for (i in seq_len(nrow(g))) {
      si <- match(g$state[i], STATES)
      j <- match(sprintf("%04d-%02d", as.integer(g$year[i]) + 1L, release_month), MONTHS)
      if (!is.na(si) && !is.na(j) && j > 12) ann[si, j] <- log(g$price[i] / mean(P[si, (j - 12):(j - 1)]))
    }
    rel <- ann
  } else {
    stop("unknown ann_rel variant: ", variant, call. = FALSE)
  }

  ff <- t(apply(rel, 1, function(x) {
    for (k in seq_along(x)) if (is.na(x[k]) && k > 1) x[k] <- x[k - 1]
    x
  }))
  mask <- ifelse(is.na(ff), 0, 1)
  ff[is.na(ff)] <- 0
  age <- t(apply(rel, 1, function(x) {
    last <- NA_real_
    out <- rep(60, length(x))
    for (k in seq_along(x)) {
      if (!is.na(x[k])) last <- k
      if (!is.na(last)) out[k] <- min(k - last, 60)
    }
    out
  }))
  list(value = ff, mask = mask, age = age / 60, variant = variant, release_month = release_month)
}