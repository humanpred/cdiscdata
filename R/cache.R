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
#' @section What callers get:
#' Every data frame these functions return is a new object, and so are its
#' column names and every one of its columns, with their attributes: none of
#' them is part of a kept table. Changing a returned data frame, including in
#' place (for example with the \code{set*()} functions of the data.table
#' package), changes only the caller's data and never what later calls
#' return.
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
#
# By default the caller gets an unshared copy (see .unshared()), which it may
# return to the user or let them change. `copy = FALSE` hands over the kept
# table itself, for a caller that only reads it, or returns only an
# .unshared() subset of it: lockBinding() protects the cache binding, not the
# contents of the object, and in-place modifiers such as
# data.table::setnames() write into whatever object they are given.
.pkg_data <- function(name, copy = TRUE) {
  if (!.cache_enabled()) {
    # A fresh read is not shared with anything.
    return(.load_pkg_data(name))
  }
  if (!exists(name, envir = .cdiscdata_cache, inherits = FALSE)) {
    assign(name, .load_pkg_data(name), envir = .cdiscdata_cache)
    lockBinding(name, .cdiscdata_cache)
  }
  tbl <- get(name, envir = .cdiscdata_cache, inherits = FALSE)
  if (copy) .unshared(tbl) else tbl
}

# The `rows` of data frame `tbl` (all by default) as a data frame whose
# object, names vector, class vector, columns, and column attribute values
# are all newly allocated, so nothing written into it in place can reach
# `tbl`. A row subset alone is not enough: `[.data.frame` allocates new
# columns but reuses the names and class vectors, and `[.Date` gives each new
# column the kept column's class vector.
.unshared <- function(tbl, rows = seq_len(nrow(tbl))) {
  out <- tbl[rows, , drop = FALSE]
  for (j in seq_along(out)) {
    if (!is.null(attributes(out[[j]]))) {
      out[[j]] <- .unshared_attributes(out[[j]])
    }
  }
  names(out) <- names(tbl)[seq_along(tbl)]
  class(out) <- class(tbl)[seq_along(class(tbl))]
  out
}

# `x` with every attribute value replaced by a newly allocated copy. Every
# column attribute in the package's tables is a plain atomic vector (the
# class of a Date column); an attribute value of any other kind would need a
# deeper copy, so it is an error rather than a value left shared.
.unshared_attributes <- function(x) {
  for (which in names(attributes(x))) {
    value <- attr(x, which, exact = TRUE)
    if (!is.atomic(value) || !is.null(attributes(value))) {
      .cdiscdata_abort(
        paste0("Cannot copy the '", which, "' attribute of a column: it is not a plain atomic vector."),
        "unshareable_attribute"
      )
    }
    attr(x, which) <- value[seq_along(value)]
  }
  x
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
# utils::data() only warns when a dataset is missing; any warning, or no
# object afterwards, is a classed error here, so nothing is returned or kept.
# This is the only place a table is read, so tests mock it to count reads.
.load_pkg_data <- function(name) {
  e <- new.env(parent = emptyenv())
  read <- tryCatch(
    utils::data(list = name, package = "cdiscdata", envir = e),
    warning = identity
  )
  if (inherits(read, "warning") || !exists(name, envir = e, inherits = FALSE)) {
    reason <- if (inherits(read, "warning")) conditionMessage(read) else "no such object"
    .cdiscdata_abort(
      paste0("Table '", name, "' could not be read from cdiscdata: ", reason, "."),
      "data_unavailable"
    )
  }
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
