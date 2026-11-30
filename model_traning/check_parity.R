
pkgload::load_all(".", quiet = TRUE)
fit <- lifewatt:::.price_lstm_fit()
fc <- fit$forecast
got <- lifewatt:::.lstm_predict(fc$state, fc$period)
dp <- max(abs(got$price - fc$price))
ds <- max(abs(got$.sd - fc$sd))
cat(sprintf("max |price diff| = %.3e   max |sd diff| = %.3e\n", dp, ds))
stopifnot(dp < 1e-4, ds < 1e-4)
cat("parity OK: pure-R forward reproduces the torch training-time forecast (float32 bound)\n")
