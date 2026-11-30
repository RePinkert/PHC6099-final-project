
suppressMessages(library(lifewatt))
ns <- asNamespace("lifewatt")
out_dir <- if (length(commandArgs(TRUE))) commandArgs(TRUE)[1] else "."
fit <- ns$.price_lstm_fit()
ph <- ns$.price_history_wide()
M <- colnames(ph)
S <- rownames(ph)
O <- "2026-07"
jo <- match(O, M)
has_c1 <- "c1_age" %in% fit$chan_names
legacy <- identical(fit$chan_names[1:8], c("price_mm", "mom_z", "rel12_z", "sin12", "cos12",
                                           "ann_mm", "ann_mask", "ann_age"))

memo <- function(f) { force(f); cache <- list(); function(months, ...) {
  k <- paste(length(months), months[1], months[length(months)], ...)
  if (is.null(cache[[k]])) cache[[k]] <<- f(months, ...)
  cache[[k]]
} }
for (nm in c(".ann_wide", ".c1_wide")) {
  unlockBinding(nm, ns); assign(nm, memo(get(nm, ns)), envir = ns); lockBinding(nm, ns)
}

fwd <- function(ws, states, origin = O) {
  X <- array(NA_real_, c(length(ws), dim(ws[[1]])))
  for (i in seq_along(ws)) X[i, , ] <- ws[[i]]
  yn <- ns$.lstm_forward_norm(X)
  t(vapply(seq_along(states), function(i) ns$.lstm_denorm(yn[i, ], states[i], origin), numeric(fit$h_max)))
}
win <- lapply(S, function(s) ns$.lstm_feature_window(s, O))
names(win) <- S
base <- fwd(win, S)[, 1]
obs_jul <- ph[, O]
jump <- base / obs_jul
stopifnot(max(abs(base - ns$.lstm_predict(S, rep("2026-08", length(S)))$price)) < 1e-10)

hist_r <- sapply(2015:2025, function(y) ph[, sprintf("%d-08", y)] / ph[, sprintf("%d-07", y)])
hist_max <- apply(hist_r, 1, max)
summ <- function(r) c(median = median(r), over_hist_max = mean(r > hist_max))
res <- list()

raw <- readxl::read_excel("data-raw/eia861m/sales_revenue.xlsx", sheet = "Monthly-States", skip = 3,
                          col_names = FALSE, col_types = "text", .name_repair = "minimal")
ym <- sprintf("%s-%02d", raw[[1]], suppressWarnings(as.integer(raw[[2]])))
tr <- suppressWarnings(as.numeric(raw[[8]]))
true_aug <- setNames(tr[ym == "2026-08"], raw[[3]][ym == "2026-08"])[S]
true_jul_x <- setNames(tr[ym == "2026-07"], raw[[3]][ym == "2026-07"])[S]
stopifnot(all(is.finite(true_aug)), max(abs(true_jul_x - obs_jul)) < 1e-9)
true_r <- true_aug / obs_jul
res$truth <- rbind(predicted = summ(jump), true = summ(true_r))
res$truth_extra <- c(
  cor_pearson = cor(jump, true_r), cor_spearman = cor(jump, true_r, method = "spearman"),
  mse_lstm = mean((base - true_aug)^2), mse_last = mean((obs_jul - true_aug)^2),
  mse_seas = mean((ph[, "2025-08"] / ph[, "2025-07"] * obs_jul - true_aug)^2),
  median_rel_err = median((true_aug - base) / base),
  share_pred_above_true = mean(base > true_aug))
per_state <- data.frame(state = S, obs_jul = obs_jul, pred_aug = base, true_aug = true_aug,
                        pred_ratio = jump, true_ratio = true_r, hist_max = hist_max)

if (legacy) {
oor <- function(w) c(
  price_frac_gt1 = mean(abs(w[, 1]) > 1), price_max = max(w[, 1]), price_last = w[36, 1],
  ann_frac_gt1 = mean(abs(w[, 6]) > 1), ann_max = max(w[, 6]), ann_last = w[36, 6],
  mom_absz_max = max(abs(w[, 2])), rel12_absz_max = max(abs(w[, 3])), c1_absz_max = if (has_c1) max(abs(w[, 9])) else NA_real_)
oor_now <- t(sapply(win, oor))
per_state <- cbind(per_state, oor_now)
oor_ref <- sapply(c("2024-07", "2025-01", "2025-06", "2026-01", "2026-07"), function(o) {
  z <- t(sapply(S, function(s) oor(ns$.lstm_feature_window(s, o))))
  c(price_last_median = median(z[, "price_last"]), price_states_last_gt1 = mean(z[, "price_last"] > 1),
    ann_last_median = median(z[, "ann_last"]), ann_states_last_gt1 = mean(z[, "ann_last"] > 1))
})
res$oor_ref <- oor_ref
res$oor_cor <- sapply(c("price_last", "price_frac_gt1", "ann_last", "ann_frac_gt1", "rel12_absz_max"),
                      function(v) cor(per_state[[v]], jump - true_r, method = "spearman"))
res$oor_cor_jump <- sapply(c("price_last", "price_frac_gt1", "ann_last", "ann_frac_gt1", "rel12_absz_max"),
                           function(v) cor(per_state[[v]], jump, method = "spearman"))

}
origins <- M[match("2012-12", M):jo]
bt <- do.call(rbind, lapply(origins, function(o) {
  j <- match(o, M)
  p1 <- fwd(lapply(S, function(s) ns$.lstm_feature_window(s, o)), S, o)[, 1]
  data.frame(origin = o, pred_ratio = median(p1 / ph[, j]),
             true_ratio = if (j < length(M)) median(ph[, j + 1] / ph[, j]) else NA_real_,
             excess = if (j < length(M)) median(p1 / ph[, j] - ph[, j + 1] / ph[, j]) else NA_real_,
             share_over_hist_max = if (substr(o, 6, 7) == "07") mean(p1 / ph[, j] > hist_max) else NA_real_)
}))
bt$excess[bt$origin == O] <- median(jump - true_r)
bt$true_ratio[bt$origin == O] <- median(true_r)
utils::write.csv(bt, file.path(out_dir, "seam_backtest_all_origins.csv"), row.names = FALSE)
res$july <- bt[substr(bt$origin, 6, 7) == "07", ]
bt$year <- substr(bt$origin, 1, 4)
res$excess_by_year <- tapply(bt$excess, bt$year, median, na.rm = TRUE)
res$pred_ratio_by_year <- tapply(bt$pred_ratio, bt$year, median)

if (legacy) {
res$ann_mask_rows <- sapply(c("2024-09", "2024-12", "2025-01", "2025-06", "2026-07"),
                            function(o) sum(ns$.lstm_feature_window("FL", o)[, 7]))
if (has_c1) {
win_2501 <- lapply(S, function(s) ns$.lstm_feature_window(s, "2025-01")); names(win_2501) <- S
c1_age_train_max <- max(vapply(win_2501, function(w) max(w[w[, 10] == 1, 11]), numeric(1)))
stopifnot(abs(c1_age_train_max - 1 / 60) < 1e-12)
bt$c1_age_months <- vapply(bt$origin, function(o) ns$.lstm_feature_window("FL", o)[36, 11] * 60, numeric(1))
res$excess_vs_c1_age <- bt[bt$origin >= "2024-01", c("origin", "c1_age_months", "pred_ratio", "true_ratio", "excess")]
res$cor_excess_c1_age_2024on <- with(bt[bt$origin >= "2024-01" & is.finite(bt$excess), ],
                                     cor(excess, c1_age_months, method = "spearman"))
}
pz <- fit$transforms$zpar
mm_of <- function(s) fit$transforms$price_minmax[[s]]
set_last_price <- function(w, s, p_new) {
  p <- ph[s, ]; p[jo] <- p_new
  mm <- mm_of(s)
  w[36, 1] <- 2 * (p_new - mm$min) / (mm$max - mm$min) - 1
  w[36, 2] <- (p[jo] / p[jo - 1] - 1 - pz$mom[1]) / pz$mom[2]
  w[36, 3] <- (p[jo] / mean(p[(jo - 11):jo]) - 1 - pz$rel12[1]) / pz$rel12[2]
  w
}
ann_prev <- function(w) {
  k <- which(M[(jo - 35):jo] >= "2025-10")
  w[k, 6] <- w[min(k) - 1, 6]
  w[k, 8] <- pmin(w[min(k) - 1, 8] + seq_along(k) / 60, 1)
  w
}
abl <- list(
  baseline = function(w, s) w,
  ann_prev_release = function(w, s) ann_prev(w),
  ann_clip_pm1 = function(w, s) { w[, 6] <- pmin(pmax(w[, 6], -1), 1); w },
  ann_zero = function(w, s) { w[, 6] <- 0; w },
  price_clip_pm1 = function(w, s) { w[, 1] <- pmin(pmax(w[, 1], -1), 1); w },
  price_jul_eq_jun = function(w, s) set_last_price(w, s, ph[s, jo - 1]),
  price_jul_eq_yoy = function(w, s) set_last_price(w, s, ph[s, "2025-07"] * ph[s, "2026-06"] / ph[s, "2025-06"]),
  mom_rel12_last_zero = function(w, s) { w[36, 2:3] <- 0; w },
  season_shift_back_1m = function(w, s) {
    mon <- as.integer(substr(M[(jo - 35):jo], 6, 7)) - 1L
    w[, 4] <- sin(2 * pi * mon / 12); w[, 5] <- cos(2 * pi * mon / 12); w
  },
  c1_zero = function(w, s) { w[, 9:11] <- 0; w },
  price_and_ann_clip = function(w, s) { w[, 1] <- pmin(pmax(w[, 1], -1), 1); w[, 6] <- pmin(pmax(w[, 6], -1), 1); w },
  c1_age_cap_train = function(w, s) { k <- w[, 10] == 1; w[k, 11] <- pmin(w[k, 11], c1_age_train_max); w },
  c1_frozen_at_2025_01 = function(w, s) { w[, 9:11] <- win_2501[[s]][, 9:11]; w },
  ann_as_no_data = function(w, s) { w[, 6] <- 0; w[, 7] <- 0; w[, 8] <- 1; w },
  ann_no_data_and_c1_age_cap = function(w, s) {
    w[, 6] <- 0; w[, 7] <- 0; w[, 8] <- 1; k <- w[, 10] == 1; w[k, 11] <- pmin(w[k, 11], c1_age_train_max); w },
  ann_no_data_c1_age_cap_price_clip = function(w, s) {
    w[, 6] <- 0; w[, 7] <- 0; w[, 8] <- 1; k <- w[, 10] == 1; w[k, 11] <- pmin(w[k, 11], c1_age_train_max)
    w[, 1] <- pmin(pmax(w[, 1], -1), 1); w },
  c1_age_cap_and_price_clip = function(w, s) {
    k <- w[, 10] == 1; w[k, 11] <- pmin(w[k, 11], c1_age_train_max); w[, 1] <- pmin(pmax(w[, 1], -1), 1); w }
)
if (!has_c1) abl <- abl[!grepl("c1", names(abl))]
res$ablation <- t(sapply(abl, function(f) {
  p1 <- fwd(lapply(S, function(s) f(win[[s]], s)), S)[, 1]
  r <- p1 / obs_jul
  c(summ(r), median_err_vs_true = median(r - true_r), mse_vs_true_aug = mean((p1 - true_aug)^2))
}))
} else cat("(sections 2 and 4 skip: they index legacy channel positions; use diagnose_seam_channels.R)\n")

utils::write.csv(per_state, file.path(out_dir, "seam_per_state.csv"), row.names = FALSE)
saveRDS(res, file.path(out_dir, "seam_diagnosis.rds"))
op <- options(digits = 4)
for (nm in names(res)) { cat("\n==", nm, "==\n"); print(res[[nm]]) }
options(op)

if (has_c1) {
fix_w <- function(w) { k <- w[, 10] == 1; w[k, 11] <- pmin(w[k, 11], c1_age_train_max)
  w[, 1] <- pmin(pmax(w[, 1], -1), 1); w }
cap_age <- function(w) { k <- w[, 10] == 1; w[k, 11] <- pmin(w[k, 11], c1_age_train_max); w }
bt2 <- do.call(rbind, lapply(M[match("2024-01", M):jo], function(o) {
  j <- match(o, M)
  ws <- lapply(S, function(s) ns$.lstm_feature_window(s, o))
  tr1 <- if (o == O) true_aug else ph[, j + 1]
  r0 <- fwd(ws, S, o)[, 1] / ph[, j]; r1 <- fwd(lapply(ws, cap_age), S, o)[, 1] / ph[, j]
  r2 <- fwd(lapply(ws, fix_w), S, o)[, 1] / ph[, j]; rt <- tr1 / ph[, j]
  data.frame(origin = o, excess_shipped = median(r0 - rt), excess_age_cap = median(r1 - rt),
             excess_age_cap_price_clip = median(r2 - rt))
}))
bt2$period <- ifelse(bt2$origin <= "2025-01", "2024-01..2025-01 (age<=1)", "2025-02..2026-07 (age 2..19)")
res$backtest_capped <- aggregate(cbind(excess_shipped, excess_age_cap, excess_age_cap_price_clip) ~ period,
                                 data = bt2, FUN = function(x) mean(abs(x)))
res$backtest_capped_median <- aggregate(cbind(excess_shipped, excess_age_cap, excess_age_cap_price_clip) ~ period,
                                        data = bt2, FUN = median)
utils::write.csv(bt2, file.path(out_dir, "seam_backtest_capped.csv"), row.names = FALSE)
saveRDS(res, file.path(out_dir, "seam_diagnosis.rds"))
cat("\n== backtest_capped (mean |excess|) ==\n"); print(res$backtest_capped, digits = 3)
cat("\n== backtest_capped (median excess) ==\n"); print(res$backtest_capped_median, digits = 3)
}
