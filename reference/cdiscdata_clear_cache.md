# Clear the session cache of cdiscdata tables

The first time a function such as
[`get_ct`](https://humanpred.github.io/cdiscdata/reference/get_ct.md),
[`get_ig`](https://humanpred.github.io/cdiscdata/reference/get_ig.md),
[`get_cdash`](https://humanpred.github.io/cdiscdata/reference/get_cdash.md),
or
[`get_dataset`](https://humanpred.github.io/cdiscdata/reference/get_dataset.md)
needs one of the package's tables, the table is read from the installed
package and kept for the rest of the R session, so later calls do not
read it again. Reading the SDTM controlled terminology table takes about
half a second, and it occupies about 30 MB in memory once kept.
`cdiscdata_clear_cache()` drops every kept table, freeing that memory;
the next call that needs a table reads it again.

## Usage

``` r
cdiscdata_clear_cache()
```

## Value

The names of the tables that were dropped, invisibly (a character
vector, empty when nothing was kept).

## Turning the cache off

Set `options(cdiscdata.cache = FALSE)` to read every table afresh on
every call and keep nothing; tables kept before the option was set stay
kept, but are not used, until the option is set back to `TRUE` (the
default) or the cache is cleared. Any value of the option other than
`TRUE`, `FALSE`, or unset is an error of class
`cdiscdata_error_invalid_cache_option`.

## What callers get

Every data frame these functions return is a new object, and so are its
column names and every one of its columns, with their attributes: none
of them is part of a kept table. Changing a returned data frame,
including in place (for example with the `set*()` functions of the
data.table package), changes only the caller's data and never what later
calls return.

## Examples

``` r
ct <- get_ct("sdtm")      # reads ct_sdtm and keeps it
ct <- get_ct("sdtm")      # uses the kept table
cdiscdata_clear_cache()

old <- options(cdiscdata.cache = FALSE)
ct <- get_ct("sdtm")      # reads ct_sdtm, keeps nothing
options(old)
```
