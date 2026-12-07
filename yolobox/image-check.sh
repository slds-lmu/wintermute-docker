#!/bin/sh
# image-check.sh — assert the slds-yolobox image's in-image contract.
#
# Purpose
#   Run as the LAST step of the Dockerfile (after `USER yolo`), so every build —
#   CI on both arches, PRs included, and a plain local `docker build` — fails if
#   the finished image breaks what a box user relies on. It asserts the same
#   facts as the probe in scripts/yolobox-doctor.sh:
#     - the default user is `yolo`,
#     - the core tools resolve on PATH (claude, R, Rscript, node, npm, git, rg, jq),
#     - OPENBLAS_NUM_THREADS=1 and LC_NUMERIC=C are set,
#     - R's BLAS and LAPACK are OpenBLAS. install_packages.R checks this too, but
#       BEFORE the later apt layers; this re-checks the final image.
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

# Core tool stack resolves on PATH for the default user.
for t in claude R Rscript node npm git rg jq; do
  if command -v "$t" >/dev/null 2>&1; then ok "on PATH: $t"; else bad "missing on PATH: $t"; fi
done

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

if [ "$fail" -eq 0 ]; then echo "image check: all passed"; else echo "image check: FAILED"; fi
exit "$fail"
