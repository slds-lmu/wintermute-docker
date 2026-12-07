# Install the R packages baked into the slds-yolobox image.
# Run from the Dockerfile via `Rscript install_packages.R`.
#
# Uses pak to resolve and install binary packages from PPM only.
#
# Repository policy:
#   - PPM (Posit Public Package Manager) is the SOLE repo: a CRAN mirror serving
#     pre-compiled noble binaries from a date-pinned snapshot (not `latest`).
#     The snapshot date is NOT stored in git: it follows a calendar rule (the
#     Sunday of the current week minus 7 days), so every build in the same week
#     uses the same date and it moves forward on its own. CI computes it and
#     passes it in as SLDS_PPM_DATE; see `ppm_date` below and the README.
# We install HARD dependencies only (Depends / Imports / LinkingTo), via
# dependencies = NA below — NOT Suggests. Reason: every hard dependency of the
# list is on CRAN and therefore in PPM, but some *Suggests* are not. Notably
# several mlr3 packages suggest mlr3proba, which was removed from CRAN and now
# lives only on the (un-date-pinned) mlr-org r-universe; installing Suggests
# (dependencies = TRUE) drags mlr3proba into the solve and makes the whole
# PPM-only resolution fail. To bake in a specific suggested extra that *is* on
# PPM, add it explicitly to `pkgs` below rather than enabling all Suggests.
#
# The PPM-only rule governs the MAIN package set (`pkgs`): we deliberately keep
# r-universe and source-only fallbacks (e.g. cloud.r-project.org) out of it, so the
# main solve stays date-pinned and any "package missing on Linux noble" condition
# surfaces as a hard pak error rather than a slow source compile that may also fail.
# The ONE documented exception is the non-PPM block at the very bottom: a couple of
# packages the i2ml lecture uses in active slides that simply are not on CRAN/PPM
# (mlr3extralearners, vistool). Those install from non-PPM sources (mlr-org r-universe
# and GitHub, respectively) in a separate, clearly-marked step and therefore float
# OUTSIDE the date pin — see that block (and its system-dependency caveat).
#
# Failure handling: pak::pak() raises a hard error (non-zero R exit) on
# resolution / install failure, but we still post-check installed.packages()
# defensively so a future pak release that downgrades errors to warnings
# still trips this layer. Being installed is not enough, though: a smoke test at
# the very end LOADS every package (and checks R uses OpenBLAS), see there.

# PPM snapshot date (issues #18, #20). Taken from the SLDS_PPM_DATE build-arg,
# which the Dockerfile exposes to this RUN as an environment variable:
#   - CI computes it with the calendar rule in the workflow's `prepare` job and
#     passes it in, so both arches and every build of a week agree, and the same
#     value is stamped into the image (ENV + label SLDS_PPM_DATE).
#   - A plain local `docker build` without the arg falls back to the SAME rule
#     here, so local and CI builds of the same week resolve the same snapshot.
#     Override with `--build-arg SLDS_PPM_DATE=YYYY-MM-DD` to rebuild an old one.
# Rule: Sunday of the current (UTC) week minus 7 days. The 7-day lag is well past
# PPM's binary-publication delay, so the snapshot is complete.
# Keep the rule identical to the workflow's `prepare` job.
ppm_date <- Sys.getenv("SLDS_PPM_DATE")
if (!nzchar(ppm_date)) {
    today <- as.Date(format(Sys.time(), "%Y-%m-%d", tz = "UTC"))
    ppm_date <- format(today - as.POSIXlt(today)$wday - 7L)
    message("[install_packages.R] SLDS_PPM_DATE not set; using calendar rule: ", ppm_date)
}
if (!grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", ppm_date) ||
    is.na(as.Date(ppm_date, format = "%Y-%m-%d"))) {
    stop("[install_packages.R] invalid SLDS_PPM_DATE: '", ppm_date,
         "' (expected YYYY-MM-DD)", call. = FALSE)
}
# The single PPM URL; every `repos` setting below uses it, so the main set and the
# non-PPM extras always resolve against the same snapshot (issue #19).
ppm_url <- paste0("https://packagemanager.posit.co/cran/__linux__/noble/", ppm_date)
message("[install_packages.R] PPM snapshot: ", ppm_url)

Sys.setenv(NOT_CRAN = "true")
install.packages(
    "pak",
    repos = sprintf(
        "https://r-lib.github.io/p/pak/stable/%s/%s/%s",
        .Platform$pkgType, R.Version()$os, R.Version()$arch
    )
)
# Repair pak's CA bundle so the NON-PPM resolution (GitHub for vistool, r-universe
# for mlr3extralearners, in the extra step at the bottom) can do TLS.
#
# Mechanism (verified against pak's source): pak does that resolution over its OWN
# embedded libcurl. At install time pak's embed_ca_certs() DOWNLOADS
# https://curl.se/ca/cacert.pem into <pak>/curl-ca-bundle.crt, and in its worker
# subprocess `.onLoad` points libcurl's CAINFO at that file
# (options(async_http_cainfo = system.file(package="pak", "curl-ca-bundle.crt"))).
# In this build that curl.se download is unreliable and leaves a file libcurl
# cannot load, so every non-PPM HTTPS query dies with "error setting certificate
# verify locations" → "Cannot query GitHub, are you offline?". (CURL_CA_BUNDLE does
# NOT help — the worker's explicit CAINFO overrides it; nor does deleting the file
# reliably, since that just falls back to libcurl's compiled default.)
#
# Fix: overwrite that cert with the always-present, valid system CA bundle
# (ca-certificates). Empirically a valid bundle at this exact path makes the
# GitHub/r-universe resolution succeed. UNCONDITIONAL overwrite is the point: the
# broken file embed_ca_certs leaves already exists, so a "create only if missing"
# guard would skip it (the bug in a previous attempt). We define this as a
# function and call it BOTH here and again immediately before the non-PPM solve
# (belt-and-suspenders, in case anything rewrites the file in between), and it
# prints a loud confirmation + sanity-checks the result so a build log shows
# unambiguously that the repair ran and produced a valid bundle.
repair_pak_ca <- function() {
    sys_ca <- "/etc/ssl/certs/ca-certificates.crt"
    pak_ca <- file.path(find.package("pak"), "curl-ca-bundle.crt")
    if (!file.exists(sys_ca)) {
        stop("system CA bundle missing at ", sys_ca,
             " — is the ca-certificates package installed?", call. = FALSE)
    }
    if (!file.copy(sys_ca, pak_ca, overwrite = TRUE)) {
        stop("could not install system CA bundle into ", pak_ca, call. = FALSE)
    }
    # Sanity-check the result is actually a PEM bundle, not a stub/error page.
    head <- readLines(pak_ca, n = 40, warn = FALSE)
    if (!any(grepl("BEGIN CERTIFICATE", head, fixed = TRUE))) {
        stop("installed pak CA bundle at ", pak_ca,
             " does not look like a PEM bundle", call. = FALSE)
    }
    message(sprintf(
        "[install_packages.R] pak CA bundle repaired: %s -> %s (%d bytes)",
        sys_ca, pak_ca, file.size(pak_ca)))
}
repair_pak_ca()
# Make PPM the SOLE repo by REPLACING the repos option outright, rather than
# pak::repo_add() which only appends PPM and leaves the default CRAN entry in
# place — that residual entry could let a package missing from the PPM snapshot
# fall back to a CRAN source compile, the exact behavior the policy above forbids.
# (pak has no repo_set/repo_rm; setting options(repos=) is the supported way, and
# is the canonical Posit/rocker pattern for the __linux__ binary URL.) pak reads
# getOption("repos"), so this single PPM entry is the only repo it resolves against.
options(
    repos = c(
        PPM = ppm_url
    )
)
pkgs <- c(
    # --- general data-science / dev toolkit ---
    "tidyverse",    # tidyverse: meta-pkg of dplyr/ggplot2/tidyr/readr — standard toolkit
    "data.table",   # data.table: fast in-memory tabular data manipulation
    "ggplot2",      # ggplot2: grammar-of-graphics plotting (also bundled in tidyverse)
    "knitr",        # knitr: dynamic report generation (Rnw / Rmd weaving)
    "devtools",     # devtools: package-development helpers (install_github, document, check)
    "RhpcBLASctl",  # RhpcBLASctl: change OpenBLAS threads inside a running session (blas_set_num_threads); the image defaults to OPENBLAS_NUM_THREADS=1, see Dockerfile/README
    # --- mlr3 ecosystem ---
    "mlr3",            # mlr3: core machine-learning framework (tasks, learners, resampling)
    "mlr3misc",        # mlr3misc: internal helper functions shared across the ecosystem
    "paradox",         # paradox: parameter spaces / hyperparameter definitions
    "mlr3data",        # mlr3data: example datasets and tasks
    "mlr3cluster",     # mlr3cluster: clustering learners and tasks
    "mlr3filters",     # mlr3filters: feature-filter methods for feature selection
    "mlr3fselect",     # mlr3fselect: wrapper feature selection
    "mlr3hyperband",   # mlr3hyperband: Hyperband / successive-halving tuners
    "mlr3inferr",      # mlr3inferr: inference on generalization error
    "mlr3learners",    # mlr3learners: extra learners (xgboost, ranger, glmnet, lightgbm, ...)
    "mlr3mbo",         # mlr3mbo: model-based (Bayesian) optimization
    "mlr3pipelines",   # mlr3pipelines: ML pipelines / preprocessing graphs
    "mlr3tuning",      # mlr3tuning: hyperparameter tuning
    "mlr3tuningspaces",# mlr3tuningspaces: predefined tuning search spaces
    "mlr3viz",         # mlr3viz: autoplot visualizations for mlr3 objects
    "bbotk",           # bbotk: black-box optimization toolkit (optimizer foundation under mlr3tuning)
    "libcmaesr",       # libcmaesr: CMA-ES backend of bbotk/mlr3tuning opt("cmaes") / tnr("cmaes") (a bbotk Suggests, so not pulled in by dependencies = NA)
    "mlr3oml",         # mlr3oml: OpenML integration (fetch tasks/datasets from openml.org)
    "mlr3measures",    # mlr3measures: standalone performance measures (used directly)
    # --- plotting / visualization helpers ---
    "gridExtra",       # gridExtra: arrange multiple grid/ggplot graphics on a page
    "patchwork",       # patchwork: compose ggplots with +/|/ operators
    "cowplot",         # cowplot: publication-style ggplot themes + plot composition
    "GGally",          # GGally: ggplot extensions (pairs plots, ggpairs, ...)
    "ggpubr",          # ggpubr: ready-made publication-ready ggplot wrappers
    "ggrepel",         # ggrepel: non-overlapping text/label geoms for ggplot
    "ggforce",         # ggforce: extra ggplot geoms/facets (zoom, marks, ...)
    "ggthemes",        # ggthemes: additional ggplot themes and scales
    "ggnewscale",      # ggnewscale: multiple independent colour/fill scales per ggplot
    "viridis",         # viridis: perceptually-uniform colour scales
    "plotly",          # plotly: interactive HTML plots (ggplotly)
    "scatterplot3d",   # scatterplot3d: base-graphics 3D scatter plots
    "plot3D",          # plot3D: base-graphics 3D surfaces/scatter
    "tikzDevice",      # tikzDevice: render R graphics to TikZ for LaTeX slides
    "gridGraphics",    # gridGraphics: convert base graphics to grid objects (grab plots)
    "png",             # png: read/write PNG bitmaps (embedding images in slides)
    "rpart.plot",      # rpart.plot: plot rpart decision trees (CART demos)
    # --- general stuff
    "reshape2",        # reshape2: melt/cast reshaping (legacy but used across slides)
    "plyr",            # plyr: split-apply-combine (legacy; some slides still use it)
    "microbenchmark",  # microbenchmark: precise timing of short code snippets
    "reticulate",      # reticulate: run Python from R (Python-in-Rmd slide chunks)
    # --- ml packages
    "mlbench",         # mlbench: benchmark ML datasets (used pervasively in examples)
    "ranger",          # ranger: fast random forests
    "kernlab",         # kernlab: kernel methods incl. SVMs (ksvm)
    "e1071",           # e1071: SVMs, naive Bayes, and misc stats utilities
    "kknn",            # kknn: weighted k-nearest-neighbour learner
    "party",           # party: conditional-inference trees/forests
    "partykit",        # partykit: toolkit for recursive partitioning / tree plots
    "DiceKriging",     # DiceKriging: Gaussian-process/kriging models (MBO demos)
    "OpenML",          # OpenML: fetch tasks/datasets from openml.org (old-stack API)
    # --- stats
    "mvtnorm",         # mvtnorm: multivariate normal/t distributions
    "kdensity",        # kdensity: flexible kernel density estimation
    # --- optimization
    "CVXR",            # CVXR: disciplined convex optimization (CVX-style modelling + solvers)
    "lpSolve",         # lpSolve: linear / integer programming solver
    "mco",             # mco: multi-criteria optimization, incl. NSGA-II
    "emoa",            # emoa: EMOA utilities (non-dominated sorting, crowding distance, hypervolume)
    # --- vistool runtime deps, pre-staged here as PPM binaries ---
    # vistool itself installs from GitHub via remotes below, but remotes does NOT
    # fetch PPM binaries (it would compile these from source). So we install
    # vistool's heavier hard deps HERE, in the binary PPM solve, and remotes then
    # only has to build vistool itself (its deps are already present). pak pulls
    # their own transitive deps (cpp11, AsioHeaders, websocket, …) as binaries too.
    "magick",          # magick: ImageMagick bindings (links libmagick++-dev)
    "webshot2",        # webshot2: screenshot htmlwidgets/plotly via headless Chromium
    "chromote",        # chromote: drive headless Chromium over the DevTools protocol
    "lhs",             # lhs: Latin hypercube samples (vistool optimization demos)
    "latex2exp",       # latex2exp: LaTeX axis labels in vistool plots (a vistool Suggests; without it vistool silently falls back to plain-text labels)
    "rootSolve",       # rootSolve: roots/steady-states of nonlinear systems
    "ContourFunctions",# ContourFunctions: contour-plot helpers
    "TestFunctions"    # TestFunctions: standard optimization test functions
)
# Network robustness. This is a NO-CACHE build that downloads ~280 packages from
# PPM (plus r-universe/GitHub below) on every rebuild, so an occasional transient
# blip on a SINGLE package download (e.g. "Failed to download backports …") would
# otherwise fail the whole image build / weekly cron. with_retries() re-runs an
# install a few times on error; pak and remotes are idempotent (a re-run keeps
# already-installed packages and only retries what's missing), so this is safe.
# We also raise the download timeout from R's stingy 60s default.
options(timeout = max(getOption("timeout"), 300L))
with_retries <- function(do, what, tries = 3L, sleep = 15) {
    for (i in seq_len(tries)) {
        ok <- tryCatch({ do(); TRUE }, error = function(e) {
            message(sprintf("[install_packages.R] %s: attempt %d/%d failed: %s",
                            what, i, tries, conditionMessage(e)))
            FALSE
        })
        if (ok) return(invisible(TRUE))
        if (i < tries) Sys.sleep(sleep)
    }
    stop(sprintf("[install_packages.R] %s: failed after %d attempts", what, tries),
         call. = FALSE)
}

# dependencies = NA -> hard deps only (Depends/Imports/LinkingTo), no Suggests.
# See the repository-policy note above for why Suggests are excluded.
with_retries(function() pak::pak(pkgs, dependencies = NA, ask = FALSE),
             "main PPM package install")
missing <- setdiff(pkgs, rownames(installed.packages()))
if (length(missing)) {
    stop("pak::pak() failed for: ", paste(missing, collapse = ", "), call. = FALSE)
}

# ── Packages NOT on CRAN/PPM — documented exception to the PPM-only policy ──────
# Two packages the i2ml lecture uses are not on CRAN/PPM, so they can't come from the
# date-pinned snapshot above. They install here, in a separate step, and therefore
# float OUTSIDE the date pin. They come from DIFFERENT non-PPM sources AND via
# DIFFERENT installers (see the per-package notes below for why):
#   - mlr3extralearners — from the mlr-org r-universe, installed via pak.
#   - vistool           — NOT on any r-universe (slds-lmu/mlr-org/... all 404); only
#                         the GitHub repo exists, so it is built from GitHub source —
#                         installed via REMOTES (not pak), to dodge a pak bug on the
#                         GitHub-zip extraction path; see the vistool note below.
# PPM is kept in `repos` so both packages' hard deps resolve from the pinned snapshot;
# dependencies = NA keeps it to hard deps only.
#
# SYSTEM DEPS: vistool imports magick and webshot2 — both satisfied by the Dockerfile:
#   - magick links libMagick++ at load time -> libmagick++-dev.
#   - webshot2/chromote launch a headless browser to rasterize htmlwidgets/plotly ->
#     chromium (from the xtradeb PPA, multi-arch), with CHROMOTE_CHROME pointing at it.
options(
    repos = c(
        mlrorg = "https://mlr-org.r-universe.dev",
        PPM    = ppm_url
    )
)
# Re-assert the CA repair right before the only pak solve that needs it (the
# non-PPM r-universe query), in case anything above rewrote pak's cert file.
repair_pak_ca()
# mlr3extralearners: from the mlr-org r-universe, via pak. It arrives as an
# r-universe tar source, which pak extracts on the tar path — NOT the GitHub-zip
# path that is broken below — so pak handles it fine.
with_retries(function() pak::pak("mlr3extralearners", dependencies = NA, ask = FALSE),
             "mlr3extralearners install")

# vistool: from GitHub, installed with REMOTES — deliberately NOT pak. WHY:
# pak extracts GitHub zipballs via zip::unzip_process(), which loads R6 from pak's
# PRIVATE bundled library (pak/library/R6). In this image that private R6's
# lazy-load DB is corrupt ("...pak/library/R6/R/R6.rdb is corrupt"), so pak fails
# DETERMINISTICALLY (both arches) the moment it packages vistool — the only
# GitHub-zip package in the set. We do NOT try to repair pak's private library
# (its deps are version-pinned to pak; overwriting them risks breaking pak). Instead
# we route vistool around pak: remotes uses base R's download + unzip + R CMD
# INSTALL, never touching pak's private library. vistool's hard deps are already
# installed as PPM BINARIES by the main `pkgs` solve above (see the "vistool
# runtime deps" block there) plus mlr3extralearners — so remotes only has to build
# vistool ITSELF and compiles nothing else. (Plain remotes/install.packages does
# not fetch PPM binaries, hence pre-staging the deps rather than letting remotes
# pull them as source.) `repos` (r-universe + PPM) covers any stray remainder;
# dependencies = NA = hard deps only, matching the policy used everywhere else.
#
# WHY install_url on the archive tarball, NOT install_github (issue #12):
# install_github talks to the GitHub REST API (api.github.com) to resolve the
# package and download the zipball. Unauthenticated, that API allows only 60
# requests/hour per IP, and shared CI runner IPs regularly exhaust it — the
# weekly no-cache cron then died on amd64 with "HTTP error 403" on every retry.
# The plain archive URL (github.com/<repo>/archive/HEAD.tar.gz -> redirects to
# codeload.github.com, pinned to the default branch's current commit) is NOT an
# API endpoint and has no such limit, so no token is needed at all — which also
# keeps the build free of BuildKit secret mounts (the image must build with the
# legacy builder too). vistool's DESCRIPTION has no `Remotes:` field, so nothing
# else here touches the API either.
if (!requireNamespace("remotes", quietly = TRUE)) {
    install.packages("remotes")  # normally present via devtools; be defensive
}
with_retries(
    function() remotes::install_url(
        "https://github.com/slds-lmu/vistool/archive/HEAD.tar.gz",
        upgrade = "never", dependencies = NA),
    "vistool install (remotes, archive URL)")

# Post-check by installed package NAME (not the install spec).
extra_names <- c("mlr3extralearners", "vistool")
missing_extra <- setdiff(extra_names, rownames(installed.packages()))
if (length(missing_extra)) {
    stop("non-PPM extras failed to install (mlr3extralearners via pak, ",
         "vistool via remotes): ",
         paste(missing_extra, collapse = ", "), call. = FALSE)
}

# ── Build-time smoke test (issue #7) ────────────────────────────────────────────
# The checks above only prove packages are INSTALLED. pak installs PPM binaries
# without ever loading them, so a binary that needs a shared library the image
# lacks (e.g. a missing system -dev/runtime lib) would pass the build and only
# fail at library() time in a user's box. So: LOAD every baked package and fail
# the build, listing every package that does not load.
#
# One fresh Rscript PER PACKAGE (in parallel), NOT one session loading them all:
#   - it mirrors what a user does (library(x) in a fresh session), so a package
#     can't pass only because another one happened to load its deps first;
#   - one session loading everything hits R's per-process DLL cap
#     (R_MAX_NUM_DLLS, default 100) — the full set needs about that many — which
#     would fail the build for a reason no real session ever runs into.
# Takes seconds: each child only loads one package and its dependencies.
smoke_names <- c(pkgs, extra_names)
rscript <- file.path(R.home("bin"), "Rscript")
smoke_one <- function(p) {
    out <- suppressWarnings(system2(
        rscript,
        c("-e", shQuote(sprintf(
            "suppressPackageStartupMessages(loadNamespace(\"%s\"))", p))),
        stdout = TRUE, stderr = TRUE))
    status <- attr(out, "status")
    # NULL = loaded fine; otherwise the child's output (R's error message).
    if (is.null(status) || identical(status, 0L)) NULL else paste(out, collapse = "\n")
}
smoke_res <- parallel::mclapply(smoke_names, smoke_one,
                                mc.cores = max(1L, parallel::detectCores()))
names(smoke_res) <- smoke_names
# mclapply returns a try-error (not NULL) if a forked worker itself dies.
smoke_failed <- Filter(Negate(is.null), smoke_res)
if (length(smoke_failed)) {
    for (p in names(smoke_failed)) {
        message(sprintf("[install_packages.R] smoke test: '%s' does not load:\n%s",
                        p, as.character(smoke_failed[[p]])))
    }
    stop("smoke test: packages installed but not loadable: ",
         paste(names(smoke_failed), collapse = ", "), call. = FALSE)
}
message(sprintf("[install_packages.R] smoke test: all %d packages load",
                length(smoke_names)))

# R must use OpenBLAS (#5). Installing libopenblas0-pthread selects it via
# update-alternatives, but nothing else verifies R actually picked it up (e.g. if
# a later install re-selected the reference BLAS). Checked in THIS process: the
# BLAS/LAPACK libraries are bound when R starts, so this is what every R session
# in the image gets. extSoftVersion() reports the resolved library path, e.g.
# /usr/lib/x86_64-linux-gnu/openblas-pthread/libblas.so.3.
blas <- extSoftVersion()[["BLAS"]]
lapack <- La_library()
message("[install_packages.R] BLAS: ", blas, " | LAPACK: ", lapack)
if (!grepl("openblas", blas, ignore.case = TRUE) ||
    !grepl("openblas", lapack, ignore.case = TRUE)) {
    stop("smoke test: R is not using OpenBLAS (BLAS: ", blas,
         ", LAPACK: ", lapack, ")", call. = FALSE)
}
