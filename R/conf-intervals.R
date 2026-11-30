
conf_scale_col <- "scale_vol12"

conf_add_scale <- function(d, P) {
  months <- colnames(P)
  s <- rep(NA_real_, nrow(d))
  for (i in seq_len(nrow(d))) {
    j <- match(d$origin[i], months)
    if (is.na(j) || j < 13) { s[i] <- NA_real_; next }
    p <- P[d$state[i], (j - 12):j]
    s[i] <- stats::sd(diff(log(p)))
  }
  d[[conf_scale_col]] <- s
  med <- stats::median(s[is.finite(s)])
  if (!is.finite(med) || med <= 0) med <- 1
  d[[conf_scale_col]][!is.finite(d[[conf_scale_col]])] <- med
  d[[conf_scale_col]] <- d[[conf_scale_col]] / med
  d
}

conf_q_empirical <- function(x, p) unname(stats::quantile(x, p, na.rm = TRUE))
conf_q_finite <- function(x, p) conf_finite_quantile(x, p)

conf_fit_iv <- function(ref, method = "shipped", nominal = CONF_NOMINAL, shrink_k = 10) {
  alpha <- 1 - nominal
  hs <- sort(unique(ref$h))
  par <- list()
  for (h in hs) {
    d <- ref[ref$h == h, ]
    p <- switch(method,
      shipped = {
        list(lo = conf_q_empirical(d$rel, alpha / 2),
             hi = conf_q_empirical(d$rel, 1 - alpha / 2),
             abs = conf_q_empirical(abs(d$rel), nominal),
             bias = conf_q_empirical(d$rel, 0.5))
      },
      conformal_asym = {
        list(lo = conf_q_finite(d$rel, alpha / 2),
             hi = conf_q_finite(d$rel, 1 - alpha / 2),
             abs = conf_q_finite(abs(d$rel), nominal),
             bias = conf_q_empirical(d$rel, 0.5))
      },
      conformal_sym = {
        q <- conf_q_finite(abs(d$rel), nominal)
        list(lo = -q, hi = q, abs = q, bias = conf_q_empirical(d$rel, 0.5))
      },
      scaled_conformal = {
        z <- d$rel / d[[conf_scale_col]]
        list(lo = conf_q_finite(z, alpha / 2), hi = conf_q_finite(z, 1 - alpha / 2),
             abs = conf_q_finite(abs(z), nominal), bias = conf_q_empirical(d$rel, 0.5))
      },
      bias_conformal = {
        b <- conf_q_empirical(d$rel, 0.5)
        rc <- (d$true - d$pred * (1 + b)) / (d$pred * (1 + b))
        list(lo = conf_q_finite(rc, alpha / 2), hi = conf_q_finite(rc, 1 - alpha / 2),
             abs = conf_q_finite(abs(rc), nominal), bias = b)
      },
      bias_scaled_conformal = {
        b <- conf_q_empirical(d$rel, 0.5)
        rc <- (d$true - d$pred * (1 + b)) / (d$pred * (1 + b))
        z <- rc / d[[conf_scale_col]]
        list(lo = conf_q_finite(z, alpha / 2), hi = conf_q_finite(z, 1 - alpha / 2),
             abs = conf_q_finite(abs(z), nominal), bias = b)
      },
      shrunk_state = {
        sp <- split(d, d$state)
        v <- vapply(sp, function(x) stats::sd(x$rel), numeric(1))
        nn <- vapply(sp, length, integer(1))
        pooled <- stats::sd(d$rel)
        s <- sqrt((nn / (nn + shrink_k)) * v^2 + (shrink_k / (nn + shrink_k)) * pooled^2)
        list(lo = conf_q_finite(d$rel / s[match(d$state, names(s))], alpha / 2),
             hi = conf_q_finite(d$rel / s[match(d$state, names(s))], 1 - alpha / 2),
             abs = conf_q_finite(abs(d$rel) / s[match(d$state, names(s))], nominal),
             bias = conf_q_empirical(d$rel, 0.5),
             state_scale = s)
      },
      stop("unknown method: ", method))
    par[[as.character(h)]] <- p
  }
  list(method = method, nominal = nominal, par = par, n_ref = nrow(ref))
}

conf_apply_iv <- function(fit, d) {
  lo <- rep(NA_real_, nrow(d)); hi <- rep(NA_real_, nrow(d))
  for (i in seq_len(nrow(d))) {
    p <- fit$par[[as.character(d$h[i])]]
    base <- d$pred[i] * (1 + p$bias)
    if (grepl("scaled", fit$method) || fit$method == "shrunk_state") {
      s <- if (!is.null(p$state_scale)) p$state_scale[[d$state[i]]] else d[[conf_scale_col]][i]
      lo[i] <- base * (1 + p$lo * s); hi[i] <- base * (1 + p$hi * s)
    } else {
      lo[i] <- base * (1 + p$lo); hi[i] <- base * (1 + p$hi)
    }
  }
  d$lo <- lo; d$hi <- hi
  d
}

conf_apply_sd_band <- function(ref, d) {
  sd_ <- numeric(length(unique(d$h)))
  for (h in sort(unique(d$h))) {
    r <- ref$rel[ref$h == h]
    q <- conf_q_empirical(abs(r), 0.85)
    sd_[as.character(h)] <- q / stats::qnorm(0.925)
  }
  d$lo <- d$pred * (1 - sd_[as.character(d$h)])
  d$hi <- d$pred * (1 + sd_[as.character(d$h)])
  d
}
