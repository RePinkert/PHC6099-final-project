
test_that("state codes normalise from USPS codes and full names", {
  expect_equal(lifewatt:::.state_code("FL"), "FL")
  expect_equal(lifewatt:::.state_code("fl"), "FL")
  expect_equal(lifewatt:::.state_code(" fl "), "FL")
  expect_equal(lifewatt:::.state_code("Florida"), "FL")
  expect_equal(lifewatt:::.state_code("district of columbia"), "DC")
  expect_equal(lifewatt:::.state_code("DC"), "DC")
  for (s in c(datasets::state.abb, "DC")) {
    expect_equal(lifewatt:::.state_code(s), s, label = s)
    if (s != "DC") {
      expect_equal(lifewatt:::.state_code(datasets::state.name[match(s, datasets::state.abb)]), s)
    }
  }
})

test_that("a ZIP handed to a state argument is refused by name, and points at the state form", {
  err <- tryCatch(lifewatt:::.state_code("32601"), error = function(e) conditionMessage(e))
  expect_match(err, "looks like a ZIP code", fixed = TRUE)
  expect_match(err, "two-letter USPS code", fixed = TRUE)
  expect_match(err, "health_measure", fixed = TRUE)
  expect_error(lifewatt:::.state_code(32601), "looks like a ZIP code", fixed = TRUE)
  expect_error(lifewatt:::.state_code("32601-4401"), "looks like a ZIP code", fixed = TRUE)
  expect_error(lifewatt:::.state_code("326014401"), "looks like a ZIP code", fixed = TRUE)
})

test_that("malformed and unknown state input fails loudly", {
  expect_error(lifewatt:::.state_code(NA), "NA", fixed = TRUE)
  expect_error(lifewatt:::.state_code(NULL), "exactly one value", fixed = TRUE)
  expect_error(lifewatt:::.state_code(c("FL", "GA")), "exactly one value", fixed = TRUE)
  expect_error(lifewatt:::.state_code(""), "empty", fixed = TRUE)
  expect_error(lifewatt:::.state_code("ZZ"), "Unknown state", fixed = TRUE)
  expect_error(lifewatt:::.state_code("Florid"), "Unknown state", fixed = TRUE)
  expect_error(lifewatt:::.state_code("FLA"), "Unknown state", fixed = TRUE)
})
