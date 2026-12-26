#!/bin/sh
# image-check.sh — assert the slds-yolobox image's in-image contract.
#
# Purpose
#   Run as the LAST step of the Dockerfile (after `USER yolo`), so every build —
#   CI on both arches, PRs included, and a plain local `docker build` — fails if
#   the finished image breaks what a box user relies on. It asserts:
#     - the default user is `yolo`,
#     - the core tools (claude, R, Rscript, node, npm, git, rg, jq) and the CLIs
#       this image adds (cspell, defuddle, yq, quarto, …) resolve on PATH from a
#       directory OUTSIDE $HOME (the home volume hides $HOME at runtime),
#     - tesseract has its German language data (deu),
#     - the system python3 imports httpx and smbclient (package smbprotocol),
#     - OPENBLAS_NUM_THREADS=1 and LC_NUMERIC=C are set,
#     - R's BLAS and LAPACK are OpenBLAS. install_packages.R checks this too, but
#       BEFORE the later apt layers; this re-checks the final image,
#     - headless chromium starts through chromote and webshot2 (the vistool
#       screenshot path, #25).
#
# Also the doctor's check (#29): scripts/yolobox-doctor.sh runs this script in a
# probe container and translates its report lines. So keep the report format
# ("  [PASS] msg", "  [FAIL] msg", detail lines indented 9 spaces) or update the
# doctor's parser with it.
#
# Scope
#   Only what the image itself provides. What yolobox adds at launch (entrypoint,
#   the /home/yolo volume, mounts) is checked inside a real box by
#   scripts/yolobox-check.sh.
#
# Also installed in the image as /usr/local/share/slds-yolobox/image-check.sh, so
# it can be re-run inside a box: `sh /usr/local/share/slds-yolobox/image-check.sh`.
#
# Exit status: 0 = all checks passed, 1 = at least one failed.
# Portability: POSIX sh.
set -u

fail=0
ok()  { printf '  [PASS] %s\n' "$1"; }
bad() { printf '  [FAIL] %s\n' "$1"; fail=1; }

echo "slds-yolobox image check"

# Default user: the image must drop privileges (Dockerfile ends with USER yolo).
u=$(id -un 2>/dev/null)
if [ "$u" = yolo ]; then ok "running as yolo"; else bad "running as '${u:-?}', expected yolo"; fi

# Tools resolve on PATH for the default user, from a directory OUTSIDE $HOME.
# At runtime yolobox mounts the persistent home volume over /home/yolo, which
# hides anything the build put there. A plain `command -v` can't catch that: the
# check runs at build time, when nothing is mounted yet. So only PATH entries
# outside $HOME count. User installs under ~/.local/bin are skipped, not flagged,
# so re-running this in a box still works. Lists:
#   - the core stack,
#   - CLIs this image adds, installed in different ways (npm -g, release binaries,
#     uv tools, apt). npm's global prefix in the base image is under $HOME
#     (cspell and defuddle were once hidden that way).
home=${HOME:-/home/yolo}
# Print the first executable "$1" found in a PATH entry outside $home; empty if none.
sys_which() {
  _old_ifs=$IFS; IFS=:
  for _d in $PATH; do
    case "$_d" in
      /*) ;;                       # absolute entries only
      *) continue ;;
    esac
    case "$_d/" in
      "$home"/*) continue ;;       # inside the (runtime-shadowed) home
    esac
    if [ -x "$_d/$1" ] && [ ! -d "$_d/$1" ]; then IFS=$_old_ifs; printf '%s\n' "$_d/$1"; return 0; fi
  done
  IFS=$_old_ifs
  return 1
}
for t in claude R Rscript node npm git rg jq \
         cspell defuddle yq air jarl starship gitleaks glow gh-dash quarto typst \
         copier mkdocs ansible ruff tofu openstack \
         pandoc pdftotext pdftoppm pdfinfo convert identify montage tesseract file; do
  if p=$(sys_which "$t"); then
    ok "on PATH outside \$HOME: $p"
  elif command -v "$t" >/dev/null 2>&1; then
    bad "$t only under \$HOME ($(command -v "$t")), hidden by the home volume at runtime"
  else
    bad "missing on PATH: $t"
  fi
done

# The German language data for tesseract (tesseract-ocr-deu) is installed; the binary
# alone only proves English OCR works.
if tesseract --list-langs 2>/dev/null | grep -qx deu; then ok "tesseract has German (deu)"
else bad "tesseract lacks German language data (deu)"; fi

# Python libraries for scripts that run with the system python3 (wintermute-gpu).
# -I ignores the user's site-packages, which are not part of the image.
if /usr/bin/python3 -I -c 'import httpx, smbclient' >/dev/null 2>&1; then ok "system python3 imports httpx and smbclient"
else bad "system python3 cannot import httpx and smbclient (smbprotocol)"; fi

# Environment defaults set by the Dockerfile's ENV block.
if [ "${OPENBLAS_NUM_THREADS:-}" = 1 ]; then ok "OPENBLAS_NUM_THREADS=1"
else bad "OPENBLAS_NUM_THREADS='${OPENBLAS_NUM_THREADS:-unset}', expected 1"; fi
if [ "${LC_NUMERIC:-}" = C ]; then ok "LC_NUMERIC=C"
else bad "LC_NUMERIC='${LC_NUMERIC:-unset}', expected C"; fi

# R still uses OpenBLAS for BLAS and LAPACK in the FINAL image. Prints the
# resolved library paths, one per line.
if command -v Rscript >/dev/null 2>&1; then
  libs=$(Rscript -e 'cat(extSoftVersion()[["BLAS"]], La_library(), sep = "\n")' 2>&1)
  blas=$(printf '%s\n' "$libs" | sed -n 1p)
  lapack=$(printf '%s\n' "$libs" | sed -n 2p)
  case "$blas" in
    *[Oo]pen[Bb][Ll][Aa][Ss]*) ok "R BLAS is OpenBLAS: $blas" ;;
    *) bad "R BLAS is not OpenBLAS: ${blas:-<none>}" ;;
  esac
  case "$lapack" in
    *[Oo]pen[Bb][Ll][Aa][Ss]*) ok "R LAPACK is OpenBLAS: $lapack" ;;
    *) bad "R LAPACK is not OpenBLAS: ${lapack:-<none>}" ;;
  esac
fi

# Headless chromium actually starts and renders, via the same chromote ->
# webshot2 path vistool uses for its plotly screenshots (#25). Loading the R
# packages (install_packages.R) doesn't prove chromium can launch in the
# container. A local HTML file, so no network is needed. Under `timeout` so a hung
# browser fails the check instead of stalling the build. The R code prints one
# "CHROME_OK <1+1> <png bytes>" line on success; anything else is a FAIL, shown
# with the error lines of R's output.
if [ ! -x "${CHROMOTE_CHROME:-}" ]; then
  bad "CHROMOTE_CHROME='${CHROMOTE_CHROME:-unset}' is not an executable chromium"
elif command -v Rscript >/dev/null 2>&1; then
  tmo=""; command -v timeout >/dev/null 2>&1 && tmo="timeout 120"
  cout=$($tmo Rscript -e '
    d <- tempfile("slds-chrome-check"); dir.create(d)
    b <- chromote::ChromoteSession$new()
    v <- b$Runtime$evaluate("1+1")$result$value
    b$close()
    html <- file.path(d, "t.html"); png <- file.path(d, "t.png")
    writeLines("<html><body><h1>slds-yolobox</h1></body></html>", html)
    invisible(webshot2::webshot(paste0("file://", html), png, vwidth = 200, vheight = 100))
    cat("CHROME_OK", v, file.size(png), "\n")
    unlink(d, recursive = TRUE)
  ' 2>&1)
  # Split the marker line into its fields: CHROME_OK <value> <bytes>.
  read -r _ val bytes <<EOF
$(printf '%s\n' "$cout" | grep '^CHROME_OK ' | tail -1)
EOF
  if [ "${val:-}" = 2 ] && [ "${bytes:-0}" -gt 0 ] 2>/dev/null; then
    ok "chromium starts via chromote and webshot2 renders a page (${bytes} byte PNG)"
  else
    bad "chromium via chromote/webshot2 failed — vistool screenshots would break:"
    # Prefer R's error lines ("Error…", rlang's "! …") and chromium's "ERROR:"
    # log lines over the traceback; fall back to the last lines of output.
    errs=$(printf '%s\n' "$cout" | grep -E '^(Error|!)|ERROR:' | head -5)
    [ -n "$errs" ] || errs=$(printf '%s\n' "$cout" | grep -v '^[[:space:]]*$' | tail -5)
    printf '%s\n' "$errs" | sed 's/^/         /'
  fi
fi

if [ "$fail" -eq 0 ]; then echo "image check: all passed"; else echo "image check: FAILED"; fi
exit "$fail"
