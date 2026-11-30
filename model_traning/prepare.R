
MONTHS <- sprintf("%04d-%02d", rep(2010:2026, each = 12), rep(1:12, 17))
MONTHS <- MONTHS[MONTHS <= "2026-07"]
N_MONTHS <- length(MONTHS)

STATES <- c(state.abb, "DC")

load_price_wide <- function(root = ".") {
  d <- utils::read.csv(file.path(root, "inst", "extdata", "price_history_slim.csv.gz"),
                       stringsAsFactors = FALSE)
  P <- matrix(NA_real_, nrow = length(STATES), ncol = N_MONTHS,
              dimnames = list(STATES, MONTHS))
  ok <- d$state %in% STATES & d$period %in% MONTHS & is.finite(d$price)
  P[cbind(match(d$state[ok], STATES), match(d$period[ok], MONTHS))] <- d$price[ok]
  imputed <- matrix(FALSE, nrow(P), N_MONTHS, dimnames = dimnames(P))
  for (i in seq_len(nrow(P))) {
    x <- P[i, ]
    if (all(is.finite(x))) next
    na <- which(!is.finite(x))
    fin <- which(is.finite(x))
    runs <- split(na, cumsum(c(1, diff(na) != 1)))
    for (r in runs) {
      if (length(r) > 3 || min(r) < min(fin) || max(r) > max(fin)) {
        stop(sprintf("unfillable price gap for %s at %s", rownames(P)[i],
                     paste(MONTHS[r], collapse = ",")))
      }
      x[r] <- stats::approx(fin, x[fin], xout = r)$y
      imputed[i, r] <- TRUE
    }
    P[i, ] <- x
  }
  stopifnot(all(is.finite(P)))
  attr(P, "imputed") <- imputed
  P
}

ANN_SOURCE <- "eia861_state_annual"

load_vsrr_logm <- function(root = ".") {
  v <- utils::read.csv(file.path(root, "inst", "extdata", "vsrr_state_quarter_slim.csv.gz"),
                       stringsAsFactors = FALSE)
  v <- v[v$rate_type == "age_adjusted", ]
  us <- v[v$state == "US", ]
  st <- v[v$state != "US", ]
  us_key <- paste(us$quarter, us$period_type)
  m <- st$rate_per_100k / us$rate_per_100k[match(paste(st$quarter, st$period_type), us_key)]
  data.frame(state = st$state, quarter = st$quarter, period_type = st$period_type,
             logm = log(m), m = m, stringsAsFactors = FALSE)
}

fit_transforms <- function(P, MONTHS, train_last = "2025-06") list(train_last = train_last)

zscore <- function(x, mu, sd) (x - mu) / sd

TARGET_TYPE <- "logratio"

ann_rel_covariate <- function(P, root = ".") {
  agg <- utils::read.csv(file.path(root, "inst", "extdata", "eia861_state_annual.csv.gz"),
                         stringsAsFactors = FALSE)
  V <- matrix(NA_real_, length(STATES), N_MONTHS, dimnames = list(STATES, MONTHS))
  for (i in seq_len(nrow(agg))) {
    si <- match(agg$state[i], STATES)
    j <- match(sprintf("%04d-10", agg$year[i] + 1L), MONTHS)
    if (!is.na(si) && !is.na(j) && j > 12) V[si, j] <- log(agg$price[i] / mean(P[si, (j - 12):(j - 1)]))
  }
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

build_price_features <- function(P, annrel, transforms) {
  n <- N_MONTHS
  mom <- cbind(NA_real_, P[, -1, drop = FALSE] / P[, -n, drop = FALSE] - 1)
  lrel12 <- t(apply(P, 1, function(x) {
    out <- rep(NA_real_, length(x))
    for (k in 12:length(x)) out[k] <- log(x[k] / mean(x[(k - 11):k]))
    out
  }))
  tr <- matrix(MONTHS <= transforms$train_last, 51, n, byrow = TRUE)
  par_of <- function(x, ok) {
    v <- c(mean(x[ok]), sd(x[ok]))
    if (!is.finite(v[2]) || v[2] == 0) v[2] <- 1
    v
  }
  p_mom <- par_of(mom, is.finite(mom) & tr)
  p_lr <- par_of(lrel12, is.finite(lrel12) & tr)
  p_ann <- par_of(annrel$value, annrel$mask == 1 & tr)
  mom[!is.finite(mom)] <- p_mom[1]
  lrel12[!is.finite(lrel12)] <- p_lr[1]
  ann_z <- zscore(annrel$value, p_ann[1], p_ann[2])
  ann_z[annrel$mask == 0] <- 0

  mon <- as.integer(substr(MONTHS, 6, 7))
  chan <- c("lrel12_z", "mom_z", "sin12", "cos12", "ann_rel_z", "ann_mask", "ann_age")
  arr <- array(NA_real_, dim = c(51, n, length(chan)), dimnames = list(STATES, MONTHS, chan))
  arr[, , "lrel12_z"] <- zscore(lrel12, p_lr[1], p_lr[2])
  arr[, , "mom_z"] <- zscore(mom, p_mom[1], p_mom[2])
  arr[, , "sin12"] <- matrix(rep(sin(2 * pi * mon / 12), each = 51), 51, n)
  arr[, , "cos12"] <- matrix(rep(cos(2 * pi * mon / 12), each = 51), 51, n)
  arr[, , "ann_rel_z"] <- ann_z
  arr[, , "ann_mask"] <- annrel$mask
  arr[, , "ann_age"] <- annrel$age
  list(arr = arr, zpar = list(mom = p_mom, lrel12 = p_lr, ann_rel = p_ann), chan = chan)
}

fit_target_transform <- function(P, origins, H) {
  r <- do.call(rbind, lapply(origins, function(j0) log(P[, j0 + seq_len(H), drop = FALSE] / P[, j0])))
  list(type = TARGET_TYPE, mu = colMeans(r), sd = apply(r, 2, sd))
}
target_norm <- function(P, s, j0, H, tt) (log(P[s, j0 + seq_len(H)] / P[s, j0]) - tt$mu) / tt$sd
target_denorm <- function(y_norm, p0, tt) p0 * exp(tt$mu + tt$sd * y_norm)
