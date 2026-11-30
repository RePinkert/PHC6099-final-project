
cache <- "data-raw/eia861m"
dir.create(cache, showWarnings = FALSE, recursive = TRUE)
src <- file.path(cache, "sales_revenue.xlsx")
if (!file.exists(src)) {
  utils::download.file("https://www.eia.gov/electricity/data/eia861m/xls/sales_revenue.xlsx",
                       src, mode = "wb", quiet = TRUE)
  writeLines(format(Sys.Date()), file.path(cache, "DOWNLOADED"))
}

raw <- readxl::read_excel(src, sheet = "Monthly-States", skip = 3, col_names = FALSE,
                          col_types = "text", .name_repair = "minimal")
d <- data.frame(
  year = suppressWarnings(as.integer(raw[[1]])), month = suppressWarnings(as.integer(raw[[2]])),
  state = raw[[3]],
  data_status = raw[[4]], price = suppressWarnings(as.numeric(raw[[8]])),
  stringsAsFactors = FALSE
)
d <- d[!is.na(d$year) & !is.na(d$month), ]
d$period <- sprintf("%04d-%02d", d$year, d$month)

states <- c(state.abb, "DC")
out <- d[d$state %in% states & d$period >= "2023-01" & d$period <= "2026-07",
         c("state", "period", "price", "data_status")]
out <- out[order(out$state, out$period), ]

stopifnot(
  nrow(out) == length(states) * 43L,
  all(is.finite(out$price) & out$price > 0),
  all(out$data_status %in% c("Final", "Preliminary"))
)
utils::write.csv(out, "inst/extdata/b1_monthly_cache.csv", row.names = FALSE)
cat(sprintf("b1 rows %d | states %d | months %d | preliminary %d (%s..%s)\n",
            nrow(out), length(unique(out$state)), length(unique(out$period)),
            sum(out$data_status == "Preliminary"),
            min(out$period[out$data_status == "Preliminary"]),
            max(out$period[out$data_status == "Preliminary"])))
