
suppressPackageStartupMessages({
  stopifnot(requireNamespace("readxl", quietly = TRUE))
})

cache <- "data-raw/eia861m"
dir.create(cache, showWarnings = FALSE, recursive = TRUE)
src <- file.path(cache, "sales_revenue.xlsx")
url <- "https://www.eia.gov/electricity/data/eia861m/xls/sales_revenue.xlsx"

if (!file.exists(src)) {
  utils::download.file(url, src, mode = "wb", quiet = TRUE)
}
writeLines(c(
  sprintf("downloaded: %s", format(Sys.Date())),
  sprintf("url: %s", url),
  sprintf("bytes: %s", file.size(src)),
  sprintf("md5: %s", unname(tools::md5sum(src)))
), file.path(cache, "DOWNLOADED"))

raw <- suppressMessages(readxl::read_excel(
  src, sheet = "Monthly-States", skip = 3, col_names = FALSE,
  col_types = rep("text", 24), .name_repair = "minimal"
))

d <- data.frame(
  year = suppressWarnings(as.integer(raw[[1]])),
  month = suppressWarnings(as.integer(raw[[2]])),
  state = raw[[3]],
  data_status = raw[[4]],
  rev = suppressWarnings(as.numeric(raw[[5]])),
  sal = suppressWarnings(as.numeric(raw[[6]])),
  cus = suppressWarnings(as.numeric(raw[[7]])),
  price = suppressWarnings(as.numeric(raw[[8]])),
  stringsAsFactors = FALSE
)
d <- d[!is.na(d$year) & !is.na(d$month), ]
d$period <- sprintf("%04d-%02d", d$year, d$month)
d <- d[order(d$state, d$period), ]

states <- c(state.abb, "DC")
out <- d[d$state %in% states, c("state", "period", "price", "rev", "sal", "cus", "data_status")]
out <- out[!duplicated(out[c("state", "period")]), ]

cat(sprintf("workbook rows(state) %d | months %s..%s | preliminary %d\n",
            nrow(out), min(out$period), max(out$period),
            sum(out$data_status == "Preliminary", na.rm = TRUE)))

dir.create("model_traning/candidates", showWarnings = FALSE, recursive = TRUE)
utils::write.csv(out, "model_traning/candidates/truth_eia861m_monthly.csv", row.names = FALSE)

seg <- out[out$period >= "2026-08" & out$period <= "2026-12", ]
utils::write.csv(seg, "model_traning/candidates/truth_extrap_segment.csv", row.names = FALSE)
cat(sprintf("extrapolation segment rows %d | %s..%s | status %s\n",
            nrow(seg), min(seg$period), max(seg$period),
            paste(unique(seg$data_status), collapse = ",")))