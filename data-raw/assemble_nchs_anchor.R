
anchor <- data.frame(
  year = c(2023L, 2024L),
  e0 = c(78.4, 79.0),
  sex = c("total", "total"),
  source = c("NCHS United States Life Tables 2023, NVSR 74/6 (released 2025-07-15)",
             "NCHS United States Life Tables 2024, NVSR 75/5 (released 2026-08-25)")
)
write.csv(anchor, "inst/extdata/nchs_life_tables.csv", row.names = FALSE)
cat("anchor rows:", nrow(anchor), "\n")
