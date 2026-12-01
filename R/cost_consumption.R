#' Calculate consumption costs using published tariff rates
#'
#' Match each consumption interval to a single tariff rate covering the whole
#' interval. The result is an estimate of the variable charge, not a bill.
#' Standing charges, discounts, billing rounding and customer-specific smart
#' charging adjustments are not included. Consumption must be in kWh (not
#' cubic metres of gas) and rates in pence per kWh.
#'
#' @param consumption Data frame with consumption, interval_start and
#'   interval_end columns, e.g. from get_consumption(group_by = NULL).
#' @param rates Data frame with value_inc_vat, valid_from and valid_to
#'   columns, e.g. from get_tariff_charges(). NA valid_to means ongoing.
#' @param payment_method Optional API payment method, e.g. "DIRECT_DEBIT".
#'   Rates without a specific payment method are also retained.
#'
#' @return A tibble preserving consumption rows and adding unit_rate_inc_vat
#'   (pence per kWh) and cost_gbp (pounds, including VAT). Unmatched intervals
#'   have missing costs and generate a warning. Overlapping rates are rejected.
#' @export
#' @examples
#' start <- as.POSIXct("2025-01-01 00:00:00", tz = "UTC")
#' consumption <- data.frame(
#'   consumption = 2, interval_start = start, interval_end = start + 1800
#' )
#' rates <- data.frame(
#'   value_inc_vat = 25, valid_from = start, valid_to = start + 3600
#' )
#' cost_consumption(consumption, rates)
cost_consumption <- function(consumption, rates, payment_method = NULL) {
  required <- c("consumption", "interval_start", "interval_end")
  if (!is.data.frame(consumption) || !all(required %in% names(consumption))) {
    cli::cli_abort(
      "Consumption must contain consumption, interval_start and interval_end."
    )
  }
  required <- c("value_inc_vat", "valid_from", "valid_to")
  if (!is.data.frame(rates) || !all(required %in% names(rates))) {
    cli::cli_abort("Rates must contain value_inc_vat, valid_from and valid_to.")
  }
  if (
    !is.numeric(consumption$consumption) || !is.numeric(rates$value_inc_vat)
  ) {
    cli::cli_abort("Consumption and unit rates must be numeric.")
  }
  if (!is.null(payment_method)) {
    if (
      !is.character(payment_method) ||
        length(payment_method) != 1L ||
        is.na(payment_method) ||
        !nzchar(payment_method) ||
        !"payment_method" %in% names(rates)
    ) {
      cli::cli_abort("Supply a single payment method present in the rate data.")
    }
    rates <- rates[
      is.na(rates$payment_method) | rates$payment_method == payment_method,
      ,
      drop = FALSE
    ]
  }

  starts <- cost_timestamp(consumption$interval_start)
  ends <- cost_timestamp(consumption$interval_end)
  if (anyNA(starts) || anyNA(ends) || any(ends <= starts)) {
    cli::cli_abort("Consumption intervals must have valid, increasing bounds.")
  }

  valid_from <- cost_timestamp(rates$valid_from)
  valid_to <- cost_timestamp(rates$valid_to)
  valid_to[is.na(rates$valid_to)] <- Inf
  if (
    anyNA(valid_from) ||
      anyNA(valid_to) ||
      any(valid_to <= valid_from) ||
      any(!is.finite(rates$value_inc_vat))
  ) {
    cli::cli_abort("Rates must have valid bounds and finite unit prices.")
  }

  rate_data <- unique(data.frame(
    from = valid_from,
    to = valid_to,
    price = rates$value_inc_vat
  ))
  rate_data <- rate_data[order(rate_data$from), , drop = FALSE]
  n <- nrow(rate_data)
  if (n > 1L && any(rate_data$from[-1L] < rate_data$to[-n])) {
    cli::cli_abort(
      "Tariff rates overlap; select a single payment method and tariff."
    )
  }

  prices <- rep(NA_real_, nrow(consumption))
  if (n > 0L) {
    index <- findInterval(starts, rate_data$from)
    matched <- which(index > 0L)
    matched <- matched[ends[matched] <= rate_data$to[index[matched]]]
    prices[matched] <- rate_data$price[index[matched]]
  }
  if (anyNA(prices)) {
    cli::cli_warn(
      "{sum(is.na(prices))} consumption interval(s) have no matching full-interval rate."
    )
  }

  consumption <- tibble::as_tibble(consumption)
  consumption$unit_rate_inc_vat <- prices
  consumption$cost_gbp <- consumption$consumption * prices / 100
  consumption
}

#' @noRd
cost_timestamp <- function(x) {
  if (inherits(x, "POSIXt")) {
    return(as.numeric(as.POSIXct(x)))
  }
  if (length(x) == 0L || all(is.na(x))) {
    return(rep(NA_real_, length(x)))
  }
  if (!is.character(x)) {
    cli::cli_abort("Timestamps must be ISO 8601 strings or POSIX date-times.")
  }
  if (!requireNamespace("lubridate", quietly = TRUE)) {
    cli::cli_abort("Install {.pkg lubridate} to parse character timestamps.")
  }
  as.numeric(lubridate::ymd_hms(x, tz = "UTC", quiet = TRUE))
}

#' Retrieve electricity consumption with estimated costs
#'
#' Fetch half-hourly electricity consumption and the matching published
#' standard unit rates for an explicitly selected single-register tariff.
#' For limitations of the estimate, see [cost_consumption()].
#'
#' @param product_code A product code.
#' @param tariff_code A single-register electricity tariff code (E-1R-).
#' @param period_from,period_to Required ISO 8601 bounds for consumption.
#' @inheritParams get_consumption
#' @inheritParams cost_consumption
#'
#' @return A tibble as returned by [cost_consumption()].
#' @export
#' @examples
#' \dontrun{
#' get_costed_consumption(
#'   "AGILE-FLEX-22-11-25", "E-1R-AGILE-FLEX-22-11-25-A",
#'   "2025-01-01T00:00:00Z", "2025-01-02T00:00:00Z"
#' )
#' }
get_costed_consumption <- function(
  product_code,
  tariff_code,
  period_from,
  period_to,
  mpan_mprn = NULL,
  serial_number = NULL,
  direction = NULL,
  api_key = get_api_key(),
  payment_method = NULL
) {
  if (
    !is.character(tariff_code) ||
      length(tariff_code) != 1L ||
      is.na(tariff_code) ||
      !startsWith(tariff_code, "E-1R-")
  ) {
    cli::cli_abort("Supply a single-register electricity tariff code (E-1R-).")
  }
  if (is.null(period_from) || is.null(period_to)) {
    cli::cli_abort("Supply both period_from and period_to.")
  }
  consumption <- get_consumption(
    meter_type = "electricity",
    mpan_mprn = mpan_mprn,
    serial_number = serial_number,
    direction = direction,
    api_key = api_key,
    period_from = period_from,
    period_to = period_to,
    group_by = NULL
  )
  if (nrow(consumption) == 0L) {
    return(tibble::tibble(
      consumption = numeric(),
      interval_start = character(),
      interval_end = character(),
      unit_rate_inc_vat = numeric(),
      cost_gbp = numeric()
    ))
  }
  # Consumption can include intervals overlapping the requested bounds.
  # Request rates for the actual full consumption intervals.
  starts <- cost_timestamp(consumption$interval_start)
  ends <- cost_timestamp(consumption$interval_end)
  if (anyNA(starts) || anyNA(ends)) {
    cli::cli_abort("Unable to parse the returned consumption intervals.")
  }
  utc <- function(x) {
    format(
      as.POSIXct(x, origin = "1970-01-01", tz = "UTC"),
      "%Y-%m-%dT%H:%M:%SZ",
      tz = "UTC"
    )
  }
  rates <- get_tariff_charges(
    product_code,
    tariff_code,
    period_from = utc(min(starts)),
    period_to = utc(max(ends))
  )
  cost_consumption(consumption, rates, payment_method)
}
