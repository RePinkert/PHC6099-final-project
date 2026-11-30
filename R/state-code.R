
.state_code <- function(x) {
  if (is.null(x) || is.list(x) || length(x) != 1L) {
    stop("state expects exactly one value (a two-letter USPS code or a full state name).",
         call. = FALSE)
  }
  if (is.na(x)) {
    stop("state is NA; a US state is required.", call. = FALSE)
  }
  s <- trimws(as.character(x))
  if (!nzchar(s)) {
    stop("state is empty; a US state is required.", call. = FALSE)
  }
  if (grepl("^[0-9]{9}$", s) || grepl("^[0-9]{5}(-[0-9]{4})?$", s)) {
    stop(sprintf(paste0(
      "'%s' looks like a ZIP code. This function takes a US state, because its data ",
      "are state-level. Use a two-letter USPS code such as 'FL' (or a full state name). ",
      "For ZCTA-level health data use health_measure()."), s),
      call. = FALSE)
  }
  ab <- c(datasets::state.abb, "DC")
  nm <- c(datasets::state.name, "District of Columbia")
  if (grepl("^[A-Za-z]{2}$", s)) {
    up <- toupper(s)
    if (up %in% ab) return(up)
  }
  hit <- match(tolower(s), tolower(nm))
  if (!is.na(hit)) return(ab[hit])
  stop(sprintf(paste0(
    "Unknown state '%s'. Use a two-letter USPS code such as 'FL', or a full state name ",
    "such as 'Florida' (DC and 'District of Columbia' are accepted)."), s),
    call. = FALSE)
}
