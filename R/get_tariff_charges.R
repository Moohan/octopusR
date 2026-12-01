#' Retrieve historical and future tariff charges
#'
#' Return all pages of published tariff charges. Standard, day and night unit
#' rates are in pence per kWh; standing charges are in pence per day. Dates
#' and payment methods are returned as supplied by the API.
#'
#' @param product_code A product code, as returned by get_products().
#' @param tariff_code A regional tariff code, starting with E- or G-.
#' @param charge_type Which charge endpoint to query.
#' @param period_from,period_to Optional ISO 8601 dates or datetimes bounding
#'   the requested period. Supply period_from if supplying period_to.
#'   Use explicit UTC offsets to avoid ambiguity around clock changes.
#' @param page_size Number of records requested per page (1 to 100).
#'
#' @return A tibble with value_exc_vat, value_inc_vat, valid_from, valid_to
#'   and payment_method columns. A missing valid_to denotes an ongoing rate.
#' @export
#' @examples
#' \dontrun{
#' get_tariff_charges(
#'   "AGILE-FLEX-22-11-25", "E-1R-AGILE-FLEX-22-11-25-A",
#'   period_from = "2023-03-26T00:00:00Z",
#'   period_to = "2023-03-27T00:00:00Z"
#' )
#' }
get_tariff_charges <- function(
  product_code,
  tariff_code,
  charge_type = c(
    "standard-unit-rates",
    "standing-charges",
    "day-unit-rates",
    "night-unit-rates"
  ),
  period_from = NULL,
  period_to = NULL,
  page_size = 100L
) {
  valid_code <- function(x) {
    is.character(x) &&
      length(x) == 1L &&
      !is.na(x) &&
      grepl("^[A-Za-z0-9_-]+$", x)
  }
  if (!valid_code(product_code)) {
    cli::cli_abort("{.arg product_code} must be a single valid product code.")
  }
  if (!valid_code(tariff_code) || !grepl("^[EG]-", tariff_code)) {
    cli::cli_abort("{.arg tariff_code} must start with E- or G-.")
  }
  charge_type <- match.arg(charge_type)
  fuel <- if (startsWith(tariff_code, "E-")) "electricity" else "gas"
  if (
    fuel == "gas" && charge_type %in% c("day-unit-rates", "night-unit-rates")
  ) {
    cli::cli_abort(
      "Day and night unit rates are only available for electricity."
    )
  }
  if (!is.null(period_to) && is.null(period_from)) {
    cli::cli_abort("Supply {.arg period_from} when using {.arg period_to}.")
  }
  for (date in list(period_from, period_to)) {
    if (!is.null(date)) {
      if (length(date) != 1L || is.na(date)) {
        cli::cli_abort("Each period bound must be a single date or datetime.")
      }
      check_datetime_format(date)
    }
  }
  if (
    !is.numeric(page_size) ||
      length(page_size) != 1L ||
      is.na(page_size) ||
      page_size < 1 ||
      page_size > 100 ||
      page_size != floor(page_size)
  ) {
    cli::cli_abort("{.arg page_size} must be an integer from 1 to 100.")
  }

  path <- paste0(
    "/v1/products/",
    product_code,
    "/",
    fuel,
    "-tariffs/",
    tariff_code,
    "/",
    charge_type,
    "/"
  )
  query <- list(
    period_from = period_from,
    period_to = period_to,
    page_size = page_size
  )
  pages <- list()
  page <- 1L

  repeat {
    resp <- octopus_api(path = path, query = query)[["content"]]
    rows <- resp[["results"]]
    if (!is.null(rows) && nrow(rows) > 0L) {
      pages[[length(pages) + 1L]] <- rows
    }
    if (is.null(resp[["next"]])) {
      break
    }
    if (is.null(rows) || nrow(rows) == 0L) {
      cli::cli_abort("The API returned an empty page with a continuation link.")
    }
    page <- page + 1L
    query$page <- page
  }

  if (length(pages) == 0L) {
    return(tibble::tibble(
      value_exc_vat = numeric(),
      value_inc_vat = numeric(),
      valid_from = character(),
      valid_to = character(),
      payment_method = character()
    ))
  }
  tibble::as_tibble(do.call(rbind, pages))
}
