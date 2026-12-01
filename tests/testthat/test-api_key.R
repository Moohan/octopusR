with_test_api_key <- function(value, code) {
  old <- Sys.getenv("OCTOPUSR_API_KEY", unset = NA_character_)
  on.exit({
    if (is.na(old)) {
      Sys.unsetenv("OCTOPUSR_API_KEY")
    } else {
      Sys.setenv(OCTOPUSR_API_KEY = old)
    }
  })
  Sys.setenv(OCTOPUSR_API_KEY = value)
  force(code)
}

test_that("Explicit API keys can be stored and retrieved", {
  with_test_api_key("", {
    set_api_key("dummy-key")
    expect_identical(get_api_key(), "dummy-key")
  })
})

test_that("Missing API keys give a useful error outside testing", {
  local_mocked_bindings(is_testing = function() FALSE)
  with_test_api_key("", {
    expect_error(get_api_key(), "No API key found")
  })
})

test_that("Testing key fallback is controlled and never needs a real secret", {
  local_mocked_bindings(
    is_testing = function() TRUE,
    testing_key = function() "dummy-key"
  )
  with_test_api_key("", {
    expect_identical(get_api_key(), "dummy-key")
  })
})
