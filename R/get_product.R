#' Retrieve an energy product by code
#'
#' Retrieve product metadata and tariffs by region, fuel, register type and
#' payment method. The nested response is preserved rather than selecting a
#' tariff automatically.
#'
#' @param product_code A product code, as returned by [get_products()].
#' @param tariffs_active_at Optional ISO 8601 date or datetime at which tariffs
#'   should be active. Defaults to the API's current datetime.
#'
#' @return A named list of product details, including nested tariff information.
#' @export
#' @examples
#' \dontrun{
#' get_product("AGILE-FLEX-22-11-25")
#' }
get_product <- function(product_code, tariffs_active_at = NULL) {
  if (
    !is.character(product_code) ||
      length(product_code) != 1L ||
      is.na(product_code) ||
      !grepl("^[A-Za-z0-9_-]+$", product_code)
  ) {
    cli::cli_abort("{.arg product_code} must be a single valid product code.")
  }
  if (!is.null(tariffs_active_at)) {
    if (length(tariffs_active_at) != 1L || is.na(tariffs_active_at)) {
      cli::cli_abort(
        "{.arg tariffs_active_at} must be a single date or datetime."
      )
    }
    check_datetime_format(tariffs_active_at)
  }

  resp <- octopus_api(
    path = paste0("/v1/products/", product_code, "/"),
    query = list(tariffs_active_at = tariffs_active_at)
  )
  resp[["content"]]
}
