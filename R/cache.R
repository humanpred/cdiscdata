#' Clear the session cache of cdiscdata tables
#'
#' The first time a function such as \code{\link{get_ct}},
#' \code{\link{get_ig}}, \code{\link{get_cdash}}, or \code{\link{get_dataset}}
#' needs one of the package's tables, the table is read from the installed
#' package and kept for the rest of the R session, so later calls do not read
#' it again. Reading the SDTM controlled terminology table takes about half a
#' second, and it occupies about 30 MB in memory once kept.
#' \code{cdiscdata_clear_cache()} drops every kept table, freeing that memory;
#' the next call that needs a table reads it again.
#'
#' @section Turning the cache off:
#' Set \code{options(cdiscdata.cache = FALSE)} to read every table afresh on
#' every call and keep nothing; tables kept before the option was set stay
#' kept, but are not used, until the option is set back to \code{TRUE} (the
#' default) or the cache is cleared. Any value of the option other than
#' \code{TRUE}, \code{FALSE}, or unset is an error of class
#' \code{cdiscdata_error_invalid_cache_option}.
#'
#' A kept table cannot be changed through the data frames these functions
#' return: changing a returned data frame changes only the caller's copy.
#'
#' @return The names of the tables that were dropped, invisibly (a character
#'   vector, empty when nothing was kept).
#' @export
#' @examples
#' ct <- get_ct("sdtm")      # reads ct_sdtm and keeps it
#' ct <- get_ct("sdtm")      # uses the kept table
#' cdiscdata_clear_cache()
#'
#' old <- options(cdiscdata.cache = FALSE)
#' ct <- get_ct("sdtm")      # reads ct_sdtm, keeps nothing
#' options(old)
cdiscdata_clear_cache <- function() {
  dropped <- sort(ls(.cdiscdata_cache, all.names = TRUE))
  rm(list = dropped, envir = .cdiscdata_cache)
  invisible(dropped)
}

# Tables read during this R session, by dataset name. Each binding is locked
# when stored, so only cdiscdata_clear_cache() can remove or replace it.
.cdiscdata_cache <- new.env(parent = emptyenv())

# Retrieve one of the package's own lazy-loaded datasets (ct_sdtm, ct_adam,
# datasets_catalogue, ...), from the session cache when it is enabled.
.pkg_data <- function(name) {
  if (!.cache_enabled()) {
    return(.load_pkg_data(name))
  }
  if (!exists(name, envir = .cdiscdata_cache, inherits = FALSE)) {
    assign(name, .load_pkg_data(name), envir = .cdiscdata_cache)
    lockBinding(name, .cdiscdata_cache)
  }
  get(name, envir = .cdiscdata_cache, inherits = FALSE)
}

# Read a dataset from the installed package, regardless of whether cdiscdata
# is attached.
#
# LazyData promises are only wired into the *search path* when a package is
# attached with library()/require(); loading just the namespace (as `::`
# does, and as every other package's `pkg::fun()` call does) does not make
# an unqualified reference to a lazy dataset resolve, even from inside the
# package's own functions defined in that namespace. utils::data() with an
# explicit envir sidesteps this: it reads the installed data directory
# directly from the package's installation metadata, independent of
# attach/namespace-load state, so it works identically from `library()`,
# `cdiscdata::fn()`, and a fresh callr::r() session with `::` alone.
#
# This is the only place a table is read, so tests mock it to count reads.
.load_pkg_data <- function(name) {
  e <- new.env(parent = emptyenv())
  utils::data(list = name, package = "cdiscdata", envir = e)
  e[[name]]
}

# Whether the session cache is used: the option cdiscdata.cache, TRUE when
# unset.
.cache_enabled <- function() {
  enabled <- getOption("cdiscdata.cache", TRUE)
  if (!is.logical(enabled) || length(enabled) != 1L || is.na(enabled)) {
    .cdiscdata_abort(
      "The option `cdiscdata.cache` must be TRUE, FALSE, or unset.",
      "invalid_cache_option"
    )
  }
  enabled
}
