test_that("Product details preserve nested tariff information", {
  product <- list(
    code = "TEST",
    single_register_electricity_tariffs = list(
      "_A" = list(direct_debit_monthly = list(code = "E-1R-TEST-A"))
    )
  )

  local_mocked_bindings(
    octopus_api = function(path, query) {
      expect_identical(path, "/v1/products/TEST/")
      expect_identical(query$tariffs_active_at, "2025-01-01")
      list(content = product)
    }
  )

  expect_identical(get_product("TEST", "2025-01-01"), product)
})

test_that("Product details default to current tariffs", {
  local_mocked_bindings(
    octopus_api = function(path, query) {
      expect_null(query$tariffs_active_at)
      list(content = list(code = "TEST"))
    }
  )
  expect_identical(get_product("TEST")$code, "TEST")
})

test_that("Invalid product details arguments fail before an API request", {
  expect_error(get_product(""), "product_code")
  expect_error(get_product(NA_character_), "product_code")
  expect_error(get_product(c("A", "B")), "product_code")
  expect_error(get_product("a/b"), "product_code")
  expect_error(get_product("TEST", "not a date"), "ISO_8601")
})
