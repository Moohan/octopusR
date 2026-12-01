test_that("Get products forwards filters and returns results", {
  products <- tibble::tibble(code = "TEST", is_green = TRUE)
  local_mocked_bindings(
    octopus_api = function(path, query, ...) {
      expect_identical(path, "/v1/products/")
      expect_true(query$is_green)
      expect_false(query$is_business)
      expect_identical(query$available_at, "2025-01-01")
      list(content = list(results = products))
    }
  )

  expect_identical(
    get_products(is_green = TRUE, available_at = "2025-01-01"),
    products
  )
})

test_that("Authenticated product requests use the supplied key", {
  local_mocked_bindings(
    octopus_api = function(path, query, use_api_key, api_key) {
      expect_true(use_api_key)
      expect_identical(api_key, "dummy")
      list(content = list(results = tibble::tibble()))
    }
  )
  expect_s3_class(
    get_products(authenticate = TRUE, api_key = "dummy"),
    "tbl_df"
  )
})

test_that("Product filters are validated", {
  expect_error(get_products(is_green = "yes"), "logical")
  expect_error(get_products(available_at = "invalid"), "ISO_8601")
})
