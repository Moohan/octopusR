test_that("Tariff charges fetch all pages and retain their order", {
  calls <- 0L
  local_mocked_bindings(
    octopus_api = function(path, query) {
      calls <<- calls + 1L
      expect_identical(
        path,
        "/v1/products/TEST/electricity-tariffs/E-1R-TEST-A/standard-unit-rates/"
      )
      expect_identical(query$period_from, "2025-01-01")
      expect_identical(query$page_size, 1L)
      if (calls == 1L) {
        expect_null(query[["page"]])
      } else {
        expect_identical(query[["page"]], 2L)
      }
      list(
        content = list(
          results = tibble::tibble(
            value_exc_vat = calls,
            value_inc_vat = calls * 1.05,
            valid_from = "2025-01-01T00:00:00Z",
            valid_to = NA_character_,
            payment_method = NA_character_
          ),
          "next" = if (calls == 1L) "page=2" else NULL
        )
      )
    }
  )
  result <- get_tariff_charges(
    "TEST",
    "E-1R-TEST-A",
    period_from = "2025-01-01",
    page_size = 1L
  )
  expect_identical(calls, 2L)
  expect_equal(result$value_inc_vat, c(1.05, 2.10))
})

test_that("Gas standing charges and empty results are supported", {
  local_mocked_bindings(
    octopus_api = function(path, query) {
      expect_identical(
        path,
        "/v1/products/TEST/gas-tariffs/G-1R-TEST-A/standing-charges/"
      )
      list(content = list(results = tibble::tibble()))
    }
  )
  result <- get_tariff_charges("TEST", "G-1R-TEST-A", "standing-charges")
  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 0L)
  expect_named(
    result,
    c(
      "value_exc_vat",
      "value_inc_vat",
      "valid_from",
      "valid_to",
      "payment_method"
    )
  )
})

test_that("Tariff inputs are validated", {
  expect_error(get_tariff_charges("A/B", "E-1R-TEST-A"), "product_code")
  expect_error(get_tariff_charges("TEST", "bad"), "tariff_code")
  expect_error(
    get_tariff_charges("TEST", "G-1R-TEST-A", "day-unit-rates"),
    "only available for electricity"
  )
  expect_error(
    get_tariff_charges("TEST", "E-1R-TEST-A", period_to = "2025-01-01"),
    "period_from"
  )
  expect_error(
    get_tariff_charges("TEST", "E-1R-TEST-A", page_size = 0),
    "page_size"
  )
})

test_that("Later page errors are not silently dropped", {
  local_mocked_bindings(
    octopus_api = function(path, query) {
      if (!is.null(query[["page"]])) {
        stop("request failed")
      }
      list(
        content = list(
          results = tibble::tibble(value_inc_vat = 10),
          "next" = "page=2"
        )
      )
    }
  )
  expect_error(get_tariff_charges("TEST", "E-1R-TEST-A"), "request failed")
})
