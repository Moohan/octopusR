test_that("Empty consumption responses do not request more pages", {
  local_mocked_bindings(
    octopus_api = function(path, query, ...) {
      expect_null(query$group_by)
      expect_identical(query$page_size, 100L)
      list(content = list(count = 0L, results = tibble::tibble()))
    }
  )
  expect_message(
    result <- get_consumption(
      "electricity",
      mpan_mprn = "123",
      serial_number = "456",
      api_key = "dummy",
      group_by = NULL
    ),
    "Returning 100 rows"
  )
  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 0L)
})

test_that("Consumption date parsing preserves equivalent instants", {
  skip_if_not_installed("lubridate")
  data <- tibble::tibble(
    consumption = 1,
    interval_start = "2025-10-26T01:30:00+01:00",
    interval_end = "2025-10-26T01:00:00Z"
  )
  expect_identical(parse_consumption_dates(data, NULL), data)
  parsed <- parse_consumption_dates(data, "UTC")
  expect_equal(
    as.numeric(difftime(
      parsed$interval_end,
      parsed$interval_start,
      units = "mins"
    )),
    30
  )
})

test_that("Parallel result failures produce a warning", {
  error <- simpleError("mock request failed")
  expect_warning(
    result <- extract_parallel_results(list(error)),
    "mock request failed"
  )
  expect_named(result[[1]], "error")
  expect_identical(result[[1]]$error, "mock request failed")
})

test_that("Explicit meter direction is limited to electricity", {
  expect_error(
    get_consumption(
      "gas",
      mpan_mprn = "123",
      serial_number = "456",
      api_key = "dummy",
      direction = "export"
    ),
    "only valid for electricity"
  )
})
