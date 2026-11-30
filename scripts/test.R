ROOT <- local({
  f <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  base <- if (length(f) > 0) dirname(sub("^--file=", "", f[1])) else "."
  normalizePath(file.path(base, ".."), winslash = "/")
})

Sys.setenv(NOT_CRAN = "true")

needed <- c("testthat", "pkgload")
missing <- needed[!vapply(needed, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) {
  cat(sprintf("test: cannot run, install %s first\n", paste(missing, collapse = ", ")))
  quit(status = 1L)
}

suppressMessages(pkgload::load_all(ROOT, quiet = TRUE, export_all = FALSE))

res <- as.data.frame(testthat::test_dir(
  file.path(ROOT, "tests", "testthat"),
  package = "lifewatt",
  reporter = "silent",
  stop_on_failure = FALSE
))

passed <- sum(res$passed)
failed <- sum(res$failed) + sum(res$error)
skipped <- sum(res$skipped)

cat(sprintf("\n  %d passed  %d failed  %d skipped\n", passed, failed, skipped))

if (failed > 0L) {
  bad <- res[res$failed > 0L | res$error > 0L, c("file", "test", "failed", "error")]
  for (i in seq_len(nrow(bad))) {
    cat(sprintf("  FAIL  %s  %s\n", bad$file[i], bad$test[i]))
  }
}

cat(sprintf("\n%s\n", if (failed == 0L) sprintf("test: %d assertions pass", passed) else sprintf("test: %d failure(s)", failed)))
quit(status = if (failed == 0L) 0L else 1L)
