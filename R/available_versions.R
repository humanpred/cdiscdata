#' List available CT versions
#'
#' @param type One of \code{"sdtm"} or \code{"adam"}.
#' @return Character vector of version date strings, newest first,
#'   e.g. \code{c("2026-03-27", "2025-09-27", ...)}.
#' @export
#' @examples
#' available_ct_versions("sdtm")
#' available_ct_versions("adam")
available_ct_versions <- function(type = c("sdtm", "adam")) {
  type <- match.arg(type)
  .ct_versions(.pkg_data(paste0("ct_", type), copy = FALSE))
}

# The release dates in a CT table, newest first, as strings (a new vector;
# `tbl` is only read).
.ct_versions <- function(tbl) {
  # valid_from must never be NA — enforced at ingestion time in data-raw/
  dates <- sort(unique(tbl$valid_from), decreasing = TRUE)
  as.character(dates)
}
