# The session cache of package tables (R/cache.R): every table is read from the
# installed package at most once per session while the cache is on, never kept
# while it is off, a failed read keeps nothing, and nothing returned to a
# caller is part of a kept table.

# Counting reads: counting_load_pkg_data() stands in for .load_pkg_data() and
# tallies the reads of each table in read_counter$reads (a named integer
# vector, in the order the tables were first read).
read_counter <- new.env(parent = emptyenv())
real_load_pkg_data <- cdiscdata:::.load_pkg_data

counting_load_pkg_data <- function(name) {
  read_counter$reads[name] <- sum(read_counter$reads[name], na.rm = TRUE) + 1L
  real_load_pkg_data(name)
}

reset_reads <- function() {
  read_counter$reads <- integer(0L)
  invisible(read_counter)
}

local_count_reads <- function(env = parent.frame()) {
  reset_reads()
  testthat::local_mocked_bindings(
    .load_pkg_data = counting_load_pkg_data,
    .package = "cdiscdata",
    .env = env
  )
  invisible(read_counter)
}

failing_load_pkg_data <- function(name) {
  stop("simulated read failure")
}

cache_contents <- function() {
  sort(ls(cdiscdata:::.cdiscdata_cache, all.names = TRUE))
}

# Every table the package ships, from the installed data index.
package_tables <- function() {
  sort(utils::data(package = "cdiscdata")$results[, "Item"])
}

test_that("with the cache off, get_ct() reads each table it needs exactly once", {
  withr::local_options(cdiscdata.cache = FALSE)
  calls <- list(
    list(type = "sdtm", version = NULL, table = "ct_sdtm"),
    list(type = "sdtm", version = available_ct_versions("sdtm")[[2L]], table = "ct_sdtm"),
    list(type = "adam", version = NULL, table = "ct_adam")
  )
  counter <- local_count_reads()
  for (call in calls) {
    reset_reads()
    get_ct(call$type, version = call$version)
    expected <- stats::setNames(c(1L, 1L), c("datasets_catalogue", call$table))
    expect_identical(counter$reads, expected)
  }
})

test_that("with the cache on, a table is read on first use and not again", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  counter <- local_count_reads()

  first <- get_ct("sdtm")
  expect_identical(counter$reads, c(datasets_catalogue = 1L, ct_sdtm = 1L))
  expect_identical(cache_contents(), c("ct_sdtm", "datasets_catalogue"))

  second <- get_ct("sdtm")
  get_ct("sdtm", version = available_ct_versions("sdtm")[[2L]])
  available_ct_versions("sdtm")
  expect_identical(counter$reads, c(datasets_catalogue = 1L, ct_sdtm = 1L))
  expect_identical(second, first)
})

test_that("every table, kept or copied from the cache, equals a fresh read", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  tables <- package_tables()
  expect_length(tables, 10L)
  for (name in tables) {
    fresh <- cdiscdata:::.load_pkg_data(name)
    expect_s3_class(fresh, "data.frame")
    expect_identical(cdiscdata:::.pkg_data(name), fresh)
    expect_identical(cdiscdata:::.pkg_data(name, copy = FALSE), fresh)
    expect_identical(cdiscdata:::.unshared(fresh), fresh)
  }
  expect_identical(cache_contents(), tables)
})

test_that("cdiscdata_clear_cache() drops every kept table and returns their names", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  expect_identical(cdiscdata_clear_cache(), character(0L))
  expect_invisible(cdiscdata_clear_cache())

  get_ct("adam")
  get_ig("ADaMIG")
  expect_identical(cdiscdata_clear_cache(), c("ct_adam", "datasets_catalogue", "ig_adam"))
  expect_identical(cache_contents(), character(0L))

  counter <- local_count_reads()
  get_ct("adam")
  expect_identical(counter$reads, c(datasets_catalogue = 1L, ct_adam = 1L))
})

test_that("with the cache off, nothing is kept and kept tables are not used", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  get_ct("adam")
  expect_identical(cache_contents(), c("ct_adam", "datasets_catalogue"))

  withr::local_options(cdiscdata.cache = FALSE)
  counter <- local_count_reads()
  get_ct("adam")
  get_ct("adam")
  expect_identical(counter$reads, c(datasets_catalogue = 2L, ct_adam = 2L))
  get_ig("ADaMIG")
  expect_identical(cache_contents(), c("ct_adam", "datasets_catalogue"))
})

test_that("an invalid cdiscdata.cache option is a classed error", {
  for (bad in list("yes", NA, c(TRUE, TRUE), 1, logical(0L))) {
    withr::with_options(list(cdiscdata.cache = bad), {
      expect_error(get_ct("adam"), class = "cdiscdata_error_invalid_cache_option")
      expect_error(list_datasets(), class = "cdiscdata_error_invalid_cache_option")
    })
  }
})

test_that("an unset cdiscdata.cache option means the cache is on", {
  withr::local_options(cdiscdata.cache = NULL)
  local_empty_cache()
  get_ct("adam")
  expect_identical(cache_contents(), c("ct_adam", "datasets_catalogue"))
})

test_that("a table that is not in the package is a classed error and is not kept", {
  local_empty_cache()
  for (cache in c(TRUE, FALSE)) {
    withr::with_options(list(cdiscdata.cache = cache), {
      expect_no_warning(
        expect_error(cdiscdata:::.pkg_data("nope"), class = "cdiscdata_error_data_unavailable")
      )
    })
    expect_false("nope" %in% cache_contents())
  }
  expect_error(cdiscdata:::.load_pkg_data("nope"), "^Table 'nope' could not be read from cdiscdata: ")
})

test_that("a read that fails keeps nothing", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  testthat::local_mocked_bindings(
    .load_pkg_data = failing_load_pkg_data,
    .package = "cdiscdata"
  )
  expect_error(get_ct("adam"), "simulated read failure")
  expect_error(cdiscdata:::.pkg_data("ct_adam"), "simulated read failure")
  expect_identical(cache_contents(), character(0L))
})

test_that("a kept table cannot be replaced in the cache environment", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  get_ct("adam")
  expect_error(
    assign("ct_adam", data.frame(), envir = cdiscdata:::.cdiscdata_cache),
    "locked binding"
  )
  expect_identical(cdiscdata:::.pkg_data("ct_adam"), cdiscdata:::.load_pkg_data("ct_adam"))
})

# Base R has no route that writes into a shared vector in place, so this test
# covers only copy-on-modify changes; that nothing returned shares memory with
# a kept table is tested by address below.
test_that("changing a returned data frame does not change what later calls return", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()

  catalogue <- list_datasets()
  catalogue$dataset[1L] <- "changed"
  names(catalogue)[1L] <- "changed"
  catalogue$extra <- 1L
  expect_identical(list_datasets(), cdiscdata:::.load_pkg_data("datasets_catalogue"))

  ig <- get_dataset("ig_adam")
  ig$label[] <- "changed"
  attr(ig, "note") <- "changed"
  expect_identical(get_dataset("ig_adam"), cdiscdata:::.load_pkg_data("ig_adam"))

  ct <- get_ct("adam")
  ct$term[] <- "changed"
  names(ct)[1L] <- "changed"
  expect_false("changed" %in% get_ct("adam")$term)
  expect_identical(names(get_ct("adam")), names(cdiscdata:::.load_pkg_data("ct_adam")))
})

# Shared memory. data.table is not in Suggests, so in-place modification is not
# tried here; instead the objects are compared by address. Base R's
# tracemem() reports an object's address. It needs R configured with
# --enable-memory-profiling, which is off by default; R-admin records that
# CRAN's macOS binary is built with it, and the Windows build reports
# capabilities("profmem") as TRUE (checked on R 4.6.1). Where it is missing,
# the address tests skip and nothing else tests in-place sharing.
object_address <- function(x) {
  address <- tracemem(x)
  untracemem(x)
  address
}

# The addresses of `x`, of every attribute value of `x`, and, for a list or
# data frame, of the same for every element, recursively: everything an
# in-place modifier (data.table::set(), setnames(), setattr(), setDT(),
# setorder()) can be pointed at. Row names are left out: R expands compact
# row names into a new vector on every access, so their address cannot be
# compared.
object_parts <- function(x) {
  parts <- object_address(x)
  for (which in setdiff(names(attributes(x)), "row.names")) {
    parts <- c(parts, object_parts(attr(x, which, exact = TRUE)))
  }
  if (is.list(x)) {
    parts <- c(parts, unlist(lapply(x, object_parts), use.names = FALSE))
  }
  parts
}

# The same parts of every kept table.
kept_parts <- function() {
  kept <- mget(cache_contents(), envir = cdiscdata:::.cdiscdata_cache)
  unlist(lapply(kept, object_parts), use.names = FALSE)
}

# Calls of every export, with every standard, table, and dataset where the
# argument names one.
export_calls <- function() {
  oldest_adam <- utils::tail(available_ct_versions("adam"), 1L)
  list(
    available_ct_versions = alist(available_ct_versions("sdtm"), available_ct_versions("adam")),
    build_domain_spec = alist(
      build_domain_spec("PP"), build_domain_spec("SUPPPP"), build_domain_spec("ADPP"),
      build_domain_spec("ADPP", adsl = FALSE), build_domain_spec("ADPP", sdtm_domain = "PP"),
      build_domain_spec("ADPP", extension = "NCA")
    ),
    # Clearing the cache returns only names it made, and would empty the cache
    # these checks compare against.
    cdiscdata_clear_cache = list(),
    cdiscdata_versions = alist(cdiscdata_versions()),
    get_cdash = c(Map(call, "get_cdash", c("CDASHIG", "CDASH")),
                  alist(get_cdash("CDASHIG", domain = "LB"))),
    get_ct = c(alist(get_ct("sdtm"), get_ct("adam")),
               list(call("get_ct", "adam", version = oldest_adam))),
    get_dataset = c(Map(call, "get_dataset", list_datasets()$dataset),
                    alist(get_dataset("ig_adam", version = "1.3"),
                          get_dataset("ct_sdtm", version = "2024-09-27"))),
    get_ig = c(Map(call, "get_ig", cdiscdata:::.ig_standards$standard),
               alist(get_ig("SDTMIG", domain = "PP"), get_ig("ADaMIG", domain = "BDS"))),
    list_datasets = alist(list_datasets()),
    schema_path = alist(schema_path("2.1")),
    stylesheet_path = alist(stylesheet_path("2.1"))
  )
}

test_that("the shared-memory check covers every export", {
  expect_setequal(names(export_calls()), getNamespaceExports("cdiscdata"))
})

test_that("nothing any export returns is part of a kept table", {
  skip_if_not(capabilities("profmem"), "tracemem() needs R built with memory profiling; in-place sharing is untested here")
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  calls <- unlist(export_calls(), recursive = FALSE)
  results <- lapply(calls, eval, envir = asNamespace("cdiscdata"))
  kept <- kept_parts()
  # ig_sources is documentation of where the IG tables came from; no
  # function reads it.
  expect_identical(cache_contents(), setdiff(package_tables(), "ig_sources"))
  for (i in seq_along(results)) {
    shared <- intersect(object_parts(results[[i]]), kept)
    expect(
      length(shared) == 0L,
      paste0(paste(deparse(calls[[i]]), collapse = " "), " returns ", length(shared),
             " part(s) of a kept table")
    )
  }
})

test_that("the shared-memory check finds a kept table that is returned as is", {
  skip_if_not(capabilities("profmem"), "tracemem() needs R built with memory profiling; in-place sharing is untested here")
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  # ct_adam has Date columns, whose class attribute a subset carries over.
  kept <- cdiscdata:::.pkg_data("ct_adam", copy = FALSE)
  date_classes <- c(object_address(attr(kept$valid_from, "class")),
                    object_address(attr(kept$valid_to, "class")))
  expect_setequal(intersect(object_parts(kept), kept_parts()), object_parts(kept))
  expect_length(object_parts(kept), 3L + ncol(kept) + length(date_classes))
  # A row subset has new columns but the kept names and class vectors, and
  # each Date column keeps the kept column's class vector.
  expect_setequal(
    intersect(object_parts(kept[1:3, ]), kept_parts()),
    c(object_address(attr(kept, "names")), object_address(attr(kept, "class")), date_classes)
  )
  expect_identical(intersect(object_parts(cdiscdata:::.unshared(kept)), kept_parts()),
                   character(0L))
})

test_that("a column's attribute values are copied, and one that cannot be is an error", {
  day <- structure(as.Date(c("2024-01-01", "2024-06-30")), unit = "day")
  expect_identical(cdiscdata:::.unshared_attributes(day), day)
  expect_identical(cdiscdata:::.unshared_attributes(1:2), 1:2)

  listed <- structure(1:2, unit = list("count"))
  expect_error(cdiscdata:::.unshared_attributes(listed),
               class = "cdiscdata_error_unshareable_attribute")
  named <- structure(1:2, unit = c(unit = "count"))
  expect_error(cdiscdata:::.unshared_attributes(named),
               class = "cdiscdata_error_unshareable_attribute")
})

test_that("a column's attribute values are newly allocated", {
  skip_if_not(capabilities("profmem"), "tracemem() needs R built with memory profiling; in-place sharing is untested here")
  day <- structure(as.Date(c("2024-01-01", "2024-06-30")), unit = "day")
  copied <- cdiscdata:::.unshared_attributes(day)
  expect_identical(intersect(object_parts(copied)[-1L], object_parts(day)), character(0L))
  tbl <- data.frame(day = as.Date(c("2024-01-01", "2024-06-30")), n = 1:2)
  expect_identical(intersect(object_parts(cdiscdata:::.unshared(tbl, 2L)), object_parts(tbl)),
                   character(0L))
})
