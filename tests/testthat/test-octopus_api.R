test_that("Public requests are constructed without credentials", {
  req <- octopus_api("v1/products/", perform = FALSE)
  expect_s3_class(req, "httr2_request")
  expect_match(req$url, "/v1/products/")
})

test_that("API errors include useful messages", {
  make_response <- function(status) {
    httr2::response(
      status_code = status,
      headers = list(`Content-Type` = "application/json"),
      body = charToRaw('{"detail":"Example error"}')
    )
  }

  expect_match(octopus_error_body(make_response(401)), "Authentication failed")
  expect_match(octopus_error_body(make_response(404)), "Resource not found")
  expect_identical(octopus_error_body(make_response(500)), "Example error")
})

test_that("API returns parsed results", {
  mock_response <- httr2::response(
    status_code = 200,
    headers = list(`Content-Type` = "application/json"),
    body = charToRaw('{"count":1,"next":null,"results":[{"code":"TEST"}]}')
  )

  mockery::stub(octopus_api, "httr2::req_perform", mock_response)
  resp <- octopus_api("v1/products/")
  expect_s3_class(resp, "octopus_api")
  expect_identical(resp$content$results, tibble::tibble(code = "TEST"))
  expect_null(resp$content[["next"]])
})
