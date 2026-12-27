# DECISIONS.md (wintermute-docker)

Decisions about the image and their reasons.

## D-?a: No global Python stack (2026-06-06)

- Python tools are installed as isolated `uv` tools. Projects bring their own environments.
- Reason: projects need different versions, and Ubuntu's protection against global installs stays useful.
- Exception (2026-12-26, #36): `httpx` and `smbprotocol` are installed for the system `python3`. Scripts in `wintermute-gpu` import them, and that repository installs no tools of its own.

## D-?b: R packages come from one dated snapshot (2026-06-30)

- All R packages come from one dated PPM snapshot, without any fallback to CRAN or r-universe.
- Reason: builds are reproducible, and a missing binary fails the build instead of starting a slow compilation.
- Exception: `mlr3extralearners` and `vistool` are not in PPM. They are installed in a separate step at the end, and their versions float.

## D-?c: Claude Code stays as the base image ships it (2026-06-30)

- The image does not install, pin or wrap Claude Code, and its self-updater stays on. How much of the host's Claude state a box sees is set in yolobox's `config.toml`.
- Accepted: the version in a box can differ from the one in the image.
- Declined: the earlier launch script, which kept versions equal and copied sessions between host and box. The self-updater bypassed it without notice (#1).

## D-?d: The R snapshot date follows a rule and is not stored in git (2026-12-07, #18, #20)

- The date is the Sunday of the current week (UTC) minus 7 days.
- Reason: all builds of a week use the same packages, the date never goes back, and after 7 days a snapshot is complete. The weekly build used to commit a new date to `main`, so images recorded the wrong commit and parallel runs got in each other's way.
- Declined: committing the date before the build, because a broken snapshot would then block `main`.

## D-?e: R uses OpenBLAS with one thread (2026-12-07, #5, #8)

- Reason for OpenBLAS: matrix products are several times faster than with the reference BLAS.
- Reason for one thread: by default, each R process uses all cores. Parallel mlr3 workers then compete for them and can be slower than with the reference BLAS. A silent slowdown is worse than having to switch on a speedup.
- Accepted: results can differ in the last digits from older images and other machines (#9).
- Declined: a small fixed number of threads.

## D-?f: The layer cache is in ghcr.io (2026-12-07, #32)

- Reason: the image has about 7 GB per architecture and does not fit into the 10 GB that GitHub Actions offers. Layers were removed while still in use, and builds started almost from zero.
- Declined: no cache at all, because most changes touch only late layers.

## D-?g: Tool versions float, with two exceptions (2026-12-09, #11, #33)

- Everything except the R packages takes the newest version at each build. The weekly build brings the updates.
- `mkdocs-material` and OpenTofu are pinned to the versions that the builder of `wintermute-intranet` and the CI of `wintermute-gpu` use, so that a check in the box gives the same result as there. If they change their version, change it here too.
- Accepted: a new release of a tool can break a build or a check without a change here.

## D-?h: The sha tag names the image built by the push (2026-12-09, #26)

- Weekly builds and manual runs on `main` build a commit again, but do not move its `:<sha>` tag.
- Accepted: "Re-run all jobs" on a push run still moves it. Only the digest is fixed.
- Declined: a separate tag for each build, and a check against overwriting. Nobody needs them so far.

## D-?i: How-tos for users are in this repository (2026-12-27, #37)

- They are in `docs/usage.md`, so that they change together with the image and are public.
- Accepted: the wiki of `slds-lmu/wintermute`, the documentation for staff, covers some of the same topics. Errors found there are reported as issues in that repository.
