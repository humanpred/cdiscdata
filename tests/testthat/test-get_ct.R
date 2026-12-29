test_that("get_ct returns data frame with correct columns", {
  ct <- get_ct("sdtm")
  expect_s3_class(ct, "data.frame")
  expect_true(all(c("codelist_code", "codelist_name", "term",
                    "decoded_value", "valid_from") %in% names(ct)))
})

test_that("get_ct NULL returns only current rows (valid_to = NA)", {
  # With the validity-date design, apply_ct_update() closes retired rows with
  # valid_to = release_date - 1. So for the latest release date, all returned
  # rows are those that are still active (valid_to = NA).
  ct <- get_ct("sdtm")
  expect_true(all(is.na(ct$valid_to)))
})

test_that("get_ct with specific version returns rows valid at that date", {
  v <- available_ct_versions("sdtm")
  if (length(v) >= 2L) {
    second_latest <- v[[2L]]
    ct <- get_ct("sdtm", version = second_latest)
    expect_true(all(ct$valid_from <= as.Date(second_latest)))
    expect_true(all(is.na(ct$valid_to) | ct$valid_to >= as.Date(second_latest)))
  } else {
    skip("Only one CT version available; skipping multi-version test.")
  }
})

test_that("get_ct aborts informatively on unknown version", {
  expect_error(
    get_ct("sdtm", version = "1999-01-01"),
    regexp = "not available"
  )
})

# The rows of `tbl`, a CT table read fresh from the package, valid at
# `version` (NULL = newest release), computed independently of get_ct().
ct_rows_at <- function(tbl, version) {
  at <- if (is.null(version)) max(tbl$valid_from) else as.Date(version)
  tbl[tbl$valid_from <= at & (is.na(tbl$valid_to) | tbl$valid_to >= at), ]
}

# Every release date in the table, newest first, as strings.
ct_releases <- function(tbl) {
  as.character(sort(unique(tbl$valid_from), decreasing = TRUE))
}

test_that("get_ct gives the rows valid at every release in the table", {
  withr::local_options(cdiscdata.cache = TRUE)
  local_empty_cache()
  for (type in c("sdtm", "adam")) {
    tbl <- cdiscdata:::.load_pkg_data(paste0("ct_", type))
    releases <- ct_releases(tbl)
    expect_identical(available_ct_versions(type), releases)
    expect_identical(get_ct(type), ct_rows_at(tbl, NULL))
    for (version in releases) {
      expect_identical(get_ct(type, version = version), ct_rows_at(tbl, version))
    }
  }
})

# With the cache off only the source of the table differs (a fresh read, which
# test-cache.R shows is identical to the kept one), and every call reads the
# table again, so the newest and the oldest release stand for the rest.
test_that("get_ct gives the same rows with the cache off", {
  withr::local_options(cdiscdata.cache = FALSE)
  for (type in c("sdtm", "adam")) {
    tbl <- cdiscdata:::.load_pkg_data(paste0("ct_", type))
    versions <- ct_releases(tbl)
    expect_identical(get_ct(type), ct_rows_at(tbl, NULL))
    for (version in versions[c(1L, length(versions))]) {
      expect_identical(get_ct(type, version = version), ct_rows_at(tbl, version))
    }
  }
})

test_that("get_ct gives the same errors for unknown input, cache on or off", {
  for (cache in c(TRUE, FALSE)) {
    withr::local_options(cdiscdata.cache = cache)
    for (type in c("sdtm", "adam")) {
      for (bad in c("1999-01-01", "not-a-date")) {
        err <- expect_error(get_ct(type, version = bad), class = "simpleError")
        expect_identical(
          conditionMessage(err),
          paste0(
            "Version '", bad, "' is not available. Available versions: ",
            paste(available_ct_versions(type), collapse = ", "), "."
          )
        )
      }
    }
    err <- expect_error(get_ct("send"), class = "simpleError")
    expect_match(conditionMessage(err), "'arg' should be one of", fixed = TRUE)
  }
})

test_that("get_ct produces no warning on NULL version", {
  expect_no_warning(get_ct("sdtm"))
})

test_that("get_ct works for adam", {
  ct <- get_ct("adam")
  expect_s3_class(ct, "data.frame")
  expect_gt(nrow(ct), 0L)
})
