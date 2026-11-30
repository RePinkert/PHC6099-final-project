
test_that("zip input is normalized (numeric, ZIP+4, 9-digit) then strictly validated", {
  expect_equal(lifewatt:::.zip5(32601), "32601")
  expect_equal(lifewatt:::.zip5("32601-4401"), "32601")
  expect_equal(lifewatt:::.zip5("326014401"), "32601")
  expect_equal(lifewatt:::.zip5(" 32601 "), "32601")
  expect_equal(lifewatt:::.zip5("01002"), "01002")
  expect_error(lifewatt:::.zip5("1002"), "leading zeros required", fixed = TRUE)
  expect_error(lifewatt:::.zip5("3260"), "Invalid zip", fixed = TRUE)
})

test_that("no ZIP-to-state mapping ships any more", {
  expect_false("zip_to_state" %in% getNamespaceExports("lifewatt"))
})
