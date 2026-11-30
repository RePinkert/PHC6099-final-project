
.tier_label <- c(
  A = "A: observed at the reported granularity",
  B = "B: observed state-level value (a blend of the state's utilities; a household's own utility can differ)",
  C = "C: modeled or synthetic estimate"
)

.confidence_tier <- function(tier) {
  stopifnot(all(tier %in% names(.tier_label)))
  unname(.tier_label[tier])
}

.within_state_spread <- function(state, year) {
  slim <- .annual_slim()
  yrs <- .annual_years()
  y <- if (any(yrs <= year)) max(yrs[yrs <= year]) else min(yrs)
  s <- slim[slim$year == y & slim$state == state & slim$eiaid != "99999" &
              is.finite(slim$price) & slim$price > 0 &
              is.finite(slim$cus) & slim$cus > 0, ]
  if (nrow(s) < 2L) {
    return(list(sd = NA_real_, n_utility = nrow(s), year = as.integer(y)))
  }
  w <- s$cus / sum(s$cus)
  mu <- sum(w * s$price)
  list(sd = sqrt(sum(w * (s$price - mu)^2)), n_utility = nrow(s), year = as.integer(y))
}
