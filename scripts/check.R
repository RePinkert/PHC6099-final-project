ROOT <- local({
  f <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  base <- if (length(f) > 0) dirname(sub("^--file=", "", f[1])) else "."
  normalizePath(file.path(base, ".."), winslash = "/")
})

rel <- function(p) sub("^\\./", "", sub(paste0("^", ROOT, "/?"), "", gsub("\\\\", "/", p)))

walk <- function(pattern, dirs = ".") {
  out <- character(0)
  for (d in dirs) {
    p <- file.path(ROOT, d)
    if (dir.exists(p)) out <- c(out, list.files(p, pattern, recursive = TRUE, full.names = TRUE))
  }
  keep <- !grepl("/(\\.git|_attic|report)/", gsub("\\\\", "/", out))
  out[keep]
}

gate_comments <- function() {
  msg <- character(0)
  files <- walk("\\.(R|r)$", c("R", "tests", "scripts", "data-raw", "audit", "autoresearch", "model_traning"))
  for (f in files) {
    pd <- try(getParseData(parse(f, keep.source = TRUE, encoding = "UTF-8")), silent = TRUE)
    if (inherits(pd, "try-error")) {
      msg <- c(msg, sprintf("%s: does not parse", rel(f)))
      next
    }
    cm <- pd[pd$token == "COMMENT", , drop = FALSE]
    if (nrow(cm) == 0) next
    bad <- cm[!grepl("^#'", cm$text), , drop = FALSE]
    if (nrow(bad) > 0) {
      msg <- c(msg, sprintf("%s:%d: %d prose comment(s), first: %s",
                            rel(f), bad$line1[1], nrow(bad), trimws(substr(bad$text[1], 1, 40))))
    }
  }
  msg
}

gate_docs <- function() {
  msg <- character(0)
  files <- walk("\\.(md|rst)$")
  allowed <- function(p) {
    r <- rel(p)
    grepl("^tests/testthat/_snaps/", r) || r %in% c("README.md", "AGENTS.md", "LICENSE.md")
  }
  for (f in files) {
    if (!allowed(f)) msg <- c(msg, sprintf("%s: documentation outside README.md / AGENTS.md", rel(f)))
  }
  if (dir.exists(file.path(ROOT, "docs"))) msg <- c(msg, "docs/: generated artifacts belong in report/")
  msg
}

gate_budget <- function() {
  msg <- character(0)
  limits <- c("README.md" = 6144L, "AGENTS.md" = 4096L)
  for (nm in names(limits)) {
    p <- file.path(ROOT, nm)
    if (!file.exists(p)) {
      msg <- c(msg, sprintf("%s: missing", nm))
      next
    }
    n <- file.size(p)
    if (n > limits[[nm]]) {
      msg <- c(msg, sprintf("%s: %d bytes, budget %d (%+d)", nm, n, limits[[nm]], n - limits[[nm]]))
    }
  }
  msg
}

gate_layout <- function() {
  msg <- character(0)
  need_file <- c("DESCRIPTION", "NAMESPACE", "README.md", "AGENTS.md", ".gitignore",
                 "scripts/check.R", "scripts/test.R", "hooks/pre-commit")
  need_dir <- c("R", "man", "tests/testthat")
  for (p in need_file) if (!file.exists(file.path(ROOT, p))) msg <- c(msg, sprintf("%s: missing", p))
  for (p in need_dir) if (!dir.exists(file.path(ROOT, p))) msg <- c(msg, sprintf("%s/: missing", p))
  if (dir.exists(file.path(ROOT, ".git"))) {
    hp <- suppressWarnings(system2("git", c("-C", shQuote(ROOT), "config", "--get", "core.hooksPath"),
                                   stdout = TRUE, stderr = FALSE))
    if (!identical(trimws(paste(hp, collapse = "")), "hooks")) {
      msg <- c(msg, "core.hooksPath is not hooks: run `git config core.hooksPath hooks` once per clone")
    }
  }
  msg
}

gate_secrets <- function() {
  msg <- character(0)
  d <- file.path(ROOT, ".secrets")
  if (dir.exists(d)) {
    for (f in list.files(d, recursive = TRUE)) {
      if (!grepl("\\.(example|gitignore)$", f)) msg <- c(msg, sprintf(".secrets/%s: a real credential, not a template", f))
    }
  }
  for (f in walk("\\.(key|pem|p12|pfx)$")) msg <- c(msg, sprintf("%s: key material in the tree", rel(f)))
  msg
}

gate_prose <- function() {
  msg <- character(0)
  rules <- list(
    "absolute local path" = "[A-Za-z]:[\\\\/](?!/)",
    "loopback or private address" = "\\b(10|127|192\\.168|172\\.(1[6-9]|2[0-9]|3[01]))\\.[0-9]{1,3}\\.[0-9]{1,3}\\b",
    "carrier-grade overlay address" = "\\b100\\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\\.[0-9]{1,3}\\.[0-9]{1,3}\\b",
    "pass or fail tick" = "[\u2713\u2714\u2717\u2718]",
    "trial counter" = "(第[ 0-9一二三四五六七八九十]+(轮|回合|次试)|round[ _-]?[0-9]+|attempt[ _-][0-9]+)",
    "serial port" = "\\bCOM[0-9]+\\b",
    "consumed plan or brief" = "(candidate-list|confidence-plan|HANDOVER|program\\.md|STATE\\.md|grill-review|redraw-brief)"
  )
  for (nm in c("README.md", "AGENTS.md")) {
    p <- file.path(ROOT, nm)
    if (!file.exists(p)) next
    lines <- readLines(p, warn = FALSE, encoding = "UTF-8")
    for (label in names(rules)) {
      hit <- grep(rules[[label]], lines, perl = TRUE)
      if (length(hit) > 0) {
        msg <- c(msg, sprintf("%s:%d: %s (%s)", nm, hit[1], label, trimws(substr(lines[hit[1]], 1, 50))))
      }
    }
  }
  msg
}

gate_exports <- function() {
  msg <- character(0)
  ns <- try(parse(file.path(ROOT, "NAMESPACE"), keep.source = FALSE), silent = TRUE)
  if (inherits(ns, "try-error")) return("NAMESPACE: does not parse")
  txt <- readLines(file.path(ROOT, "NAMESPACE"), warn = FALSE)
  ex <- sub("^export\\((.*)\\)$", "\\1", grep("^export\\(", txt, value = TRUE))
  ex <- gsub("[\"']", "", ex)
  rd <- list.files(file.path(ROOT, "man"), "\\.Rd$", full.names = TRUE)
  aliases <- character(0)
  for (f in rd) aliases <- c(aliases, sub("^\\\\alias\\{(.*)\\}$", "\\1", grep("^\\\\alias\\{", readLines(f, warn = FALSE), value = TRUE)))
  for (e in ex) if (!e %in% aliases) msg <- c(msg, sprintf("NAMESPACE exports %s, man/ has no \\alias{%s}", e, e))
  msg
}

gate_artifacts <- function() {
  msg <- character(0)
  junk <- c(walk("\\.tar\\.gz$"), walk("\\.Rcheck$"))
  for (d in c(list.dirs(ROOT, recursive = TRUE))) {
    if (grepl("\\.Rcheck$|_files$", gsub("\\\\", "/", d))) {
      junk <- c(junk, d)
    }
  }
  junk <- unique(junk[!grepl("/(\\.git|_attic|report)/", gsub("\\\\", "/", junk))])
  for (f in junk) msg <- c(msg, sprintf("%s: build artifact in the tree", rel(f)))
  msg
}

GATES <- list(
  comments = gate_comments,
  docs = gate_docs,
  budget = gate_budget,
  layout = gate_layout,
  secrets = gate_secrets,
  prose = gate_prose,
  exports = gate_exports,
  artifacts = gate_artifacts
)

main <- function() {
  failed <- 0L
  for (nm in names(GATES)) {
    msg <- tryCatch(GATES[[nm]](), error = function(e) sprintf("%s gate crashed: %s", nm, conditionMessage(e)))
    if (length(msg) == 0) {
      cat(sprintf("  ok    %s\n", nm))
    } else {
      failed <- failed + 1L
      cat(sprintf("  FAIL  %s\n", nm))
      for (m in msg) cat(sprintf("          %s\n", m))
    }
  }
  cat(sprintf("\n%s\n", if (failed == 0L) "check: all gates pass" else sprintf("check: %d gate(s) failed", failed)))
  quit(status = if (failed == 0L) 0L else 1L)
}

main()
