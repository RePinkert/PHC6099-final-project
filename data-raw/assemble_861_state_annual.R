
options(timeout = 900)
cache <- "data-raw/eia861"
dir.create(cache, showWarnings = FALSE, recursive = TRUE)
STATES <- c(state.abb, "DC")
base <- "https://www.eia.gov/electricity/data/eia861/archive/zip/"

src_of <- function(y) {
  if (y <= 2011) {
    list(zip = sprintf("f861%02d.zip", y %% 100), member = sprintf("file2_%d.xls", y))
  } else {
    list(zip = sprintf("f861%d.zip", y), member = NA_character_)
  }
}

extract_year <- function(y) {
  s <- src_of(y)
  z <- file.path(cache, s$zip)
  if (!file.exists(z)) utils::download.file(paste0(base, s$zip), z, mode = "wb", quiet = TRUE)
  members <- utils::unzip(z, list = TRUE)$Name
  m <- if (is.na(s$member)) grep(sprintf("^Sales_Ult_Cust_%d\\.xlsx?$", y), members, value = TRUE) else s$member
  stopifnot(length(m) == 1, m %in% members)
  dir <- file.path(cache, y)
  dir.create(dir, showWarnings = FALSE)
  f <- utils::unzip(z, files = m, exdir = dir, junkpaths = TRUE)
  raw <- suppressMessages(readxl::read_excel(f, sheet = "States", col_names = FALSE, col_types = "text",
                                             .name_repair = "minimal"))
  h1 <- as.character(unlist(raw[1, ])); h3 <- tolower(gsub("\\s+", " ", as.character(unlist(raw[3, ]))))
  col <- function(pat) { k <- grep(pat, h3); stopifnot(length(k) >= 1); k[1] }
  res <- which(h1 == "RESIDENTIAL")
  stopifnot(length(res) == 1)
  d <- data.frame(
    year = y,
    eiaid = raw[[col("^utility number")]], state = raw[[col("^state$")]],
    part = raw[[col("^part$")]], service_type = raw[[col("^service.type")]],
    data_type = substr(raw[[col("^data type")]], 1, 1),
    rev = suppressWarnings(as.numeric(raw[[res]])), sal = suppressWarnings(as.numeric(raw[[res + 1]])),
    cus = suppressWarnings(as.numeric(raw[[res + 2]])), stringsAsFactors = FALSE)
  d <- d[-(1:3), ]
  d <- d[d$service_type == "Bundled" & d$part == "A", ]
  d$price <- 100 * d$rev / d$sal
  d <- d[is.finite(d$price) & d$price > 0, ]
  d$type_rank <- ifelse(d$data_type == "O", 0L, 1L)
  d <- d[order(d$eiaid, d$state, d$type_rank, d$rev), ]
  d[!duplicated(paste(d$eiaid, d$state)), c("year", "eiaid", "state", "rev", "sal", "cus", "price")]
}

old <- do.call(rbind, lapply(2010:2022, extract_year))
new <- utils::read.csv("inst/extdata/eia861_annual_slim.csv.gz", stringsAsFactors = FALSE,
                       colClasses = c(eiaid = "character"))
stopifnot(identical(sort(unique(new$year)), 2023:2025))
u <- rbind(old, new[, names(old)])
u <- u[u$state %in% STATES & u$eiaid != "99999" & is.finite(u$cus) & u$cus > 0, ]
agg <- stats::aggregate(cbind(wsum = u$price * u$cus, customers = u$cus, n_utilities = 1),
                        by = list(state = u$state, year = u$year), sum)
agg$price <- agg$wsum / agg$customers
out <- agg[order(agg$state, agg$year), c("state", "year", "price", "customers", "n_utilities")]

cover <- table(factor(out$state, STATES), factor(out$year, 2010:2025))
if (any(cover == 0)) {
  miss <- which(cover == 0, arr.ind = TRUE)
  print(data.frame(state = rownames(cover)[miss[, 1]], year = colnames(cover)[miss[, 2]]))
  stop("state-years missing from the annual covariate (see above)")
}
stopifnot(all(out$price > 1 & out$price < 100), all(cover == 1))

con <- gzfile("inst/extdata/eia861_state_annual.csv.gz", "wt")
utils::write.csv(out, con, row.names = FALSE)
close(con)
cat(sprintf("eia861_state_annual: %d rows | %d states | years %d..%d\n", nrow(out),
            length(unique(out$state)), min(out$year), max(out$year)))
print(stats::aggregate(cbind(median_price = price, median_utilities = n_utilities) ~ year, out, median))
