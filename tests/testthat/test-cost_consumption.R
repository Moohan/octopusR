test_that("Costs use whole intervals, VAT-inclusive prices and preserve order", {
  start <- as.POSIXct("2025-01-01", tz = "UTC")
  consumption <- tibble::tibble(
    consumption = c(2, 1, 3),
    interval_start = start + c(1800, 0, 3600),
    interval_end = start + c(3600, 1800, 5400)
  )
  rates <- tibble::tibble(
    value_inc_vat = c(-5, 25),
    valid_from = start + c(1800, 0),
    valid_to = c(as.POSIXct(NA), start + 1800)
  )
  result <- cost_consumption(consumption, rates)
  expect_identical(result$consumption, consumption$consumption)
  expect_equal(result$unit_rate_inc_vat, c(-5, 25, -5))
  expect_equal(result$cost_gbp, c(-0.10, 0.25, -0.15))
})

test_that("A rate must cover the full interval", {
  start <- as.POSIXct("2025-01-01", tz = "UTC")
  consumption <- tibble::tibble(
    consumption = 2,
    interval_start = start,
    interval_end = start + 3600
  )
  rates <- tibble::tibble(
    value_inc_vat = c(10, 20),
    valid_from = start + c(0, 1800),
    valid_to = start + c(1800, 3600)
  )
  expect_warning(result <- cost_consumption(consumption, rates), "no matching")
  expect_true(is.na(result$cost_gbp))
})

test_that("Payment-method ambiguity is not silently resolved", {
  start <- as.POSIXct("2025-01-01", tz = "UTC")
  consumption <- tibble::tibble(
    consumption = 2,
    interval_start = start,
    interval_end = start + 1800
  )
  rates <- tibble::tibble(
    value_inc_vat = c(10, 20),
    valid_from = start,
    valid_to = start + 3600,
    payment_method = c("DIRECT_DEBIT", "NON_DIRECT_DEBIT")
  )
  expect_error(cost_consumption(consumption, rates), "overlap")
  expect_equal(
    cost_consumption(consumption, rates, "DIRECT_DEBIT")$cost_gbp,
    0.2
  )
})

test_that("Equivalent timestamps across the DST transition match", {
  skip_if_not_installed("lubridate")
  consumption <- tibble::tibble(
    consumption = 1,
    interval_start = "2025-10-26T01:30:00+01:00",
    interval_end = "2025-10-26T01:00:00Z"
  )
  rates <- tibble::tibble(
    value_inc_vat = 10,
    valid_from = "2025-10-26T00:30:00Z",
    valid_to = "2025-10-26T01:00:00Z"
  )
  expect_equal(cost_consumption(consumption, rates)$cost_gbp, 0.1)
})

test_that("Costed consumption requests half-hour readings and full rate bounds", {
  skip_if_not_installed("lubridate")
  local_mocked_bindings(
    get_consumption = function(meter_type, group_by, ...) {
      expect_identical(meter_type, "electricity")
      expect_null(group_by)
      tibble::tibble(
        consumption = 2,
        interval_start = "2025-01-01T00:00:00Z",
        interval_end = "2025-01-01T00:30:00Z"
      )
    },
    get_tariff_charges = function(
      product_code,
      tariff_code,
      period_from,
      period_to
    ) {
      expect_identical(product_code, "TEST")
      expect_identical(tariff_code, "E-1R-TEST-A")
      expect_identical(period_from, "2025-01-01T00:00:00Z")
      expect_identical(period_to, "2025-01-01T00:30:00Z")
      tibble::tibble(
        value_inc_vat = 25,
        valid_from = period_from,
        valid_to = period_to
      )
    }
  )
  result <- get_costed_consumption(
    "TEST",
    "E-1R-TEST-A",
    "2025-01-01",
    "2025-01-02",
    api_key = "dummy"
  )
  expect_equal(result$cost_gbp, 0.5)
  expect_error(
    get_costed_consumption("TEST", "G-1R-TEST-A", NULL, NULL),
    "electricity"
  )
})
