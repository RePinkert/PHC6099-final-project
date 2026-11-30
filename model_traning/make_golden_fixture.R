
pkgload::load_all(".", quiet = TRUE)
st <- c("FL", "AK", "CA", "DC", "NY", "TX", "WY")
pe <- c("2026-08", "2026-10", "2026-12")
g <- expand.grid(period = pe, state = st, stringsAsFactors = FALSE)
g <- g[order(match(g$state, st), match(g$period, pe)), ]
out <- lifewatt:::.lstm_predict(g$state, g$period)
out <- out[, c("state", "period", "h", "price", ".sd", "q_lo", "q_hi")]
dir.create("tests/testthat/fixtures", showWarnings = FALSE, recursive = TRUE)
utils::write.csv(out, "tests/testthat/fixtures/price_lstm_golden.csv", row.names = FALSE)
cat("wrote tests/testthat/fixtures/price_lstm_golden.csv:", nrow(out), "rows\n")
print(out)
