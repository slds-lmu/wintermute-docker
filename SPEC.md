# SPEC

What the image, its build and the check scripts do. How to use the image:
`README.md` and `docs/usage.md`.

## Purpose

`slds-yolobox` is the container image in which SLDS members and their AI coding
agents work. It extends the upstream image of
[yolobox](https://github.com/finbarr/yolobox) with the tools that SLDS lectures,
papers, R packages and infrastructure repositories need.

## Components

| Component | Task |
| --- | --- |
| `yolobox/Dockerfile` | Defines the image. Build context is `yolobox/`. |
| `yolobox/install_packages.R` | Installs and test-loads the R packages |
| `yolobox/image-check.sh` | Checks the finished image as the last build step; also installed in the image |
| `yolobox/gitconfig`, `zshrc`, `zsh_aliases`, `starship-extra.toml` | Shell, prompt and git configuration in the image |
| `.github/workflows/docker-yolobox.yml` | Builds the image and publishes it |
| `.github/workflows/lint.yml` | Checks code, workflows and spelling |
| `.github/dependabot.yml` | Opens one pull request a month for new major versions of the actions |
| `scripts/yolobox-doctor.sh` | Checks a yolobox installation from the host |
| `scripts/yolobox-check.sh` | Checks a running box from inside |

## Image contents

The image is built from `ghcr.io/finbarr/yolobox:latest` and keeps what that image
ships: among others `claude`, `node`, `npm`, `uv`, `git`, `gh`, `rg`, `fd`, `bat`,
`fzf` and `jq`. The build runs as `root`; the finished image runs as the unprivileged
user `yolo`.

### Tools

| Group | Added by this image | Version |
| --- | --- | --- |
| Shell | locales, procps, aggregate, tmux, parallel, bc, xz-utils, dtrx, sqlite3, graphviz, file, zoxide, tealdeer (`tldr`), hyperfine, `yq`, `glow` | floats |
| Shell scripts | bats, shellcheck | floats |
| Git and GitHub | git-lfs, git-delta (the pager for `git diff`, `log`, `show`), `gh-dash`, `gitleaks` | floats |
| C and C++ | clang, clangd, clang-tidy, ccache, gdb, valgrind, cppcheck; development headers for R and Python packages with native code | floats |
| Documents | texlive-full, pandoc, `quarto`, `typst`, tidy, qpdf, poppler-utils, ImageMagick, tesseract with English and German | floats |
| Browser | Chromium from the xtradeb PPA, for `webshot2` and `chromote` in R; always runs with `--no-sandbox` | floats |
| R | current R from the CRAN apt repository, `air` (formatter), `jarl` (linter) | floats |
| Python tools | `copier`, `ruff`, `openstack`, `ansible-core` with the collections `ansible.posix`, `community.general` and `community.docker`, `mkdocs` with Material for MkDocs | floats; `mkdocs-material` pinned (`MKDOCS_MATERIAL_VERSION`) |
| Python libraries | `httpx`, `smbprotocol` for the system `python3` | floats |
| Infrastructure | `tofu` (OpenTofu) | pinned (`TOFU_VERSION`) |
| Node tools | `cspell`, `defuddle` | floats |

"Floats" means that every build which runs the step takes the newest version that the
source offers.

- The Python tools are isolated `uv` tools under `/opt/uv/tools`. The Python version is
  the one of Ubuntu 24.04 (3.12).
- Everything is installed outside `/home/yolo`, because yolobox mounts a volume there
  at run time.

### R packages

`install_packages.R` lists the packages: the mlr3 ecosystem, the tidyverse, and what
the SLDS lectures use for plots, learners, data sets and optimization.

- They are installed with `pak` as binaries from one dated snapshot of the Posit Public
  Package Manager (PPM). Only hard dependencies are added.
- The snapshot date is the Sunday of the current week (UTC) minus 7 days. The build
  argument `SLDS_PPM_DATE` (`YYYY-MM-DD`) overrides it.
- `mlr3extralearners` (from the mlr-org r-universe) and `vistool` (from GitHub) are not
  in the snapshot; their versions float.
- The build fails if one of the packages does not load.

R uses the multi-threaded OpenBLAS for BLAS and LAPACK, with one thread by default.

### Environment

| Variable | Value | Effect |
| --- | --- | --- |
| `SHELL` | `/bin/zsh` | Subprocesses use zsh |
| `LC_NUMERIC` | `C` | `.` is the decimal separator, whatever `LANG` says |
| `OPENBLAS_NUM_THREADS` | `1` | One BLAS thread per process |
| `CHROMOTE_CHROME` | `/usr/bin/chromium` | The browser that `chromote` starts |
| `STARSHIP_CONFIG` | `/etc/starship.toml` | Prompt configuration |

The interactive shell is zsh with autosuggestions, syntax highlighting, the fzf key
bindings and the starship prompt; an interactive bash hands over to it unless `NO_ZSH`
is set. The configuration is in `/etc`, and `~/.zshrc` and `~/.zsh_aliases` can override
it. It sets `EDITOR` and `VISUAL` to `vim`, puts `~/.local/bin` first on `PATH`, and
defines a few aliases, e.g. `R` without saving or restoring the workspace.

Claude Code comes unchanged from the base image, with its self-updater on.

### Provenance

Each image records how it was built. The values are environment variables, readable
inside a box with `env | grep SLDS_`, and OCI labels, readable with `docker image inspect`.

| Variable | Meaning | Label `org.opencontainers.image.…` |
| --- | --- | --- |
| `SLDS_IMAGE_REVISION` | Commit the image was built from (full sha) | `revision` |
| `SLDS_IMAGE_CREATED` | Build time | `created` |
| `SLDS_BASE_IMAGE` | Base image | `base.name` |
| `SLDS_BASE_DIGEST` | Digest of the base image at build time | `base.digest` |
| `SLDS_PPM_DATE` | Date of the R package snapshot | none |

CI passes them as build arguments, the same for both architectures. In a local build
they are `unknown`, except `SLDS_BASE_IMAGE`. The commit and the snapshot date together
reproduce the R packages from the snapshot.

## Build and publication

CI builds `linux/amd64` and `linux/arm64`, each on a runner of that architecture, and
joins them into one image under `ghcr.io/slds-lmu/slds-yolobox`. A plain `docker build`
without buildx also works.

| Event | Effect |
| --- | --- |
| Push to `main` that changes `yolobox/` or the build workflow | Build and publish |
| Pull request to `main` with such a change | Build only |
| Manual run | Build and publish |
| Every Sunday, 03:00 UTC | Build without the layer cache and publish |

- Runs on `main` wait for each other. Of several waiting runs, GitHub keeps only the
  newest. A new push to a pull request cancels its older run.
- If a build fails, no tag moves.
- Except for the weekly build, unchanged layers come from a cache in the same ghcr.io
  package, under the tags `buildcache-linux-amd64` and `buildcache-linux-arm64`. Pull
  requests only read it.

### Tags

| Tag | Points to | Moves |
| --- | --- | --- |
| `:latest` | the newest build of `main` | with every build of `main` |
| `:YYYY-MM-DD` | the last build of `main` on that day (UTC) | with every further build on that day |
| `:<sha>` (7 characters) | the image built by the push of that commit | only if that run is repeated with "Re-run all jobs" |

The weekly build and manual runs on `main` do not set `:<sha>`. A manual run on another
branch sets only `:<sha>`, and each further run of the same commit moves it. Only the
digest names one image for good.

## Checks

### In the build: `image-check.sh`

Runs as `yolo` in the finished image; a failure fails the build. In a box:
`sh /usr/local/share/slds-yolobox/image-check.sh`. It checks that

- the user is `yolo`;
- the main tools are on `PATH` outside `$HOME`;
- tesseract has its German data, and the system `python3` imports `httpx` and
  `smbclient` (from `smbprotocol`);
- `OPENBLAS_NUM_THREADS` and `LC_NUMERIC` are set, and R uses OpenBLAS;
- Chromium starts through `chromote` and `webshot2` renders a page.

### In CI: `lint.yml`

Runs on every push to `main` and every pull request: `shellcheck -S warning` on the
shell scripts, `air format --check` and `jarl check` on the R code, `actionlint` on the
workflows, and `cspell` on all files except `LICENSE` and the word list.

### On the host: `yolobox-doctor.sh`

Read-only. It checks and reports

- the `yolobox` program, Claude Code on the host, and a reachable container runtime;
- `config.toml`: image, and whether the source of each mount exists;
- Windows line endings in the shell scripts;
- the local image: digest, date, labels and provenance;
- the image itself, by running its `image-check.sh` in a temporary container;
- for information, the Claude Code plugins and skills on the host.

Exit status: 0 without a `FAIL`, 1 with at least one, 2 for wrong usage.

### In a box: `yolobox-check.sh`

Refuses to run on the host, because it tries to write into read-only mounts. It reads
paths and settings from `/run/yolobox/context.json` (or `$YOLOBOX_CONTEXT_FILE`) and
checks

- containment: privileges, writable and read-only paths, visible host files,
  credentials, push rights of the GitHub token, network access, Docker socket;
- function: R, LaTeX, git, Claude Code, node, a C compiler, disk space, `sudo`, and
  whether `$HOME` persists.

| Result | Meaning |
| --- | --- |
| `FAIL` | A containment boundary is broken: do not use `--dangerously-skip-permissions` |
| `WARN` | Something is open by design (GitHub push, network), or a function is missing |
| `INFO` | Neutral information |

Exit status: 0 without a `FAIL`, 1 with at least one, 2 on the host or for wrong usage.
All test files are removed again, except `~/.yolobox-check.persist`, by which the next
run sees that `$HOME` persisted (not written in `--scratch` mode).
