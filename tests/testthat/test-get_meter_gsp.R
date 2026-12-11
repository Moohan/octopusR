test_that("Can get a meter GSP without a live API", {
  local_mocked_bindings(
    octopus_api = function(path) {
      expect_identical(as.character(path), "/v1/electricity-meter-points/123")
      list(content = list(gsp = "_A"))
    }
  )
  expect_identical(get_meter_gsp("123"), "_A")
})

test_that("Missing meter point is rejected", {
  expect_error(get_meter_gsp(mpan = NA), "Meter details were missing")
  expect_error(get_meter_gsp(mpan = ""), "Meter details were missing")
})
