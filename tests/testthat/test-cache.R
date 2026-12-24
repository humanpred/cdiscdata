# The session cache of package tables (R/cache.R): every table is read from the
# installed package at most once per session while the cache is on, never kept
# while it is off, and a kept table cannot be changed through what is returned.

# Replace .load_pkg_data() for the calling test with a wrapper that counts the
# reads of each table in `counter$reads` (a named integer vector).
local_count_reads <- function(env = parent.frame()) {
  counter <- new.env(parent = emptyenv())
  counter$reads <- integer(0L)
  real_load <- cdiscdata:::.load_pkg_data
  testthat::local_mocked_bindings(
    .load_pkg_data = function(name) {
      counter$reads[name] <- sum(counter$reads[name], na.rm = TRUE) + 1L
      real_load(name)
    },
    .package = "cdiscdata",
    .env = env
  )
  counter
}

cache_contents <- function() {
  sort(ls(cdiscdata:::.cdiscdata_cache, all.names = TRUE))
}

test_that("with the cache off, get_ct() reads each table it needs exactly once", {
  withr::local_options(cdiscdata.cache = FALSE)
  calls <- list(
    list(type = "sdtm", version = NULL, table = "ct_sdtm"),
    list(type = "sdtm", version = available_ct_versions("sdtm")[[2L]], table = "ct_sdtm"),
    list(type = "adam", version = NULL, table = "ct_adam")
  )
  for (call in calls) {
    counter <- local_count_reads()
    get_ct(call$type, version = call$version)
    expected <- stats::setNames(c(1L, 1L), c("datasets_catalogue", call$table))
    expect_identical(counter$reads, expected)
  }
})

test_that("with the cache on, a table is read on first use and not again", {
  withr::local_options(cdiscdata.cache = TRUE)
  cdiscdata_clear_cache()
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

test_that("the cache holds the same object a fresh read gives", {
  withr::local_options(cdiscdata.cache = TRUE)
  cdiscdata_clear_cache()
  for (name in c("ct_adam", "datasets_catalogue", "ig_adam")) {
    expect_identical(cdiscdata:::.pkg_data(name), cdiscdata:::.load_pkg_data(name))
    expect_identical(cdiscdata:::.pkg_data(name), cdiscdata:::.load_pkg_data(name))
  }
})

test_that("cdiscdata_clear_cache() drops every kept table and returns their names", {
  withr::local_options(cdiscdata.cache = TRUE)
  cdiscdata_clear_cache()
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
  cdiscdata_clear_cache()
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
  cdiscdata_clear_cache()
  get_ct("adam")
  expect_identical(cache_contents(), c("ct_adam", "datasets_catalogue"))
})

test_that("changing a returned data frame does not change the kept table", {
  withr::local_options(cdiscdata.cache = TRUE)
  cdiscdata_clear_cache()

  # list_datasets() and get_dataset() on a whole IG table return the kept
  # object itself, not a subset of it.
  catalogue <- list_datasets()
  catalogue$dataset[1L] <- "changed"
  catalogue$extra <- 1L
  expect_identical(list_datasets(), cdiscdata:::.load_pkg_data("datasets_catalogue"))

  ig <- get_dataset("ig_adam")
  ig$label[] <- "changed"
  attr(ig, "note") <- "changed"
  expect_identical(get_dataset("ig_adam"), cdiscdata:::.load_pkg_data("ig_adam"))

  ct <- get_ct("adam")
  ct$term[] <- "changed"
  expect_identical(get_ct("adam"), get_ct("adam"))
  expect_false("changed" %in% get_ct("adam")$term)
})

test_that("a kept table cannot be replaced in the cache environment", {
  withr::local_options(cdiscdata.cache = TRUE)
  cdiscdata_clear_cache()
  get_ct("adam")
  expect_error(
    assign("ct_adam", data.frame(), envir = cdiscdata:::.cdiscdata_cache),
    "locked binding"
  )
  expect_identical(cdiscdata:::.pkg_data("ct_adam"), cdiscdata:::.load_pkg_data("ct_adam"))
})
