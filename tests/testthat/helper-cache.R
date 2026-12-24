# Empty the session cache of package tables now, and again when the calling
# test ends, so no test file depends on what an earlier one left kept.
local_empty_cache <- function(env = parent.frame()) {
  cdiscdata_clear_cache()
  withr::defer(cdiscdata_clear_cache(), envir = env)
  invisible(NULL)
}
