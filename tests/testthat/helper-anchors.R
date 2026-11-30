
anchor_zip_fl <- "32601"
anchor_zip_ak <- "99501"
anchor_zip_multi <- "28657"
anchor_zip_single <- "01002"

anchor_state_fl <- "FL"
anchor_state_ak <- "AK"
anchor_state_nc <- "NC"
anchor_state_ma <- "MA"

anchor_price_fl_2026_07 <- 15.03
anchor_price_ak_2023_01 <- 21.73
anchor_e0_2023 <- 78.4
anchor_e0_2024 <- 79.0

anchor_health_diabetes_value <- 7.7
anchor_health_diabetes_low   <- 6.8
anchor_health_diabetes_high  <- 8.7
anchor_health_bphigh_value   <- 24.0
anchor_health_bphigh_low     <- 21.4
anchor_health_bphigh_high    <- 26.9
anchor_health_n_measures_fl  <- 28L
anchor_health_n_measures_max <- 35L

read_places_fixture <- function(zip5) {
  utils::read.csv(testthat::test_path("fixtures", "places_32601.csv"), colClasses = "character")
}

provenance_required <- c("source", "level", "degraded_from", "mapping_vintage", "provisional")
expect_provenance_cols <- function(df) testthat::expect_contains(names(df), provenance_required)
