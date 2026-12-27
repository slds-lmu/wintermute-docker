# wintermute-docker: SLDS container images

This repository builds the project's container images. Today that is a single
image — **yolobox** — a data-science / dev sandbox layered on top of the upstream
[`ghcr.io/finbarr/yolobox`](https://github.com/finbarr/yolobox) base.

## Layout

```
.
├── CLAUDE.md              # rules
├── LICENSE                # MIT (covers this repo's files, not the software in the image)
├── README.md              # this file
├── .gitattributes         # forces LF line endings for all text files (Windows checkouts)
├── air.toml               # R formatter settings (same as the SLDS / mlr-org R repos)
├── cspell.json            # spell-check config (cSpell editor extension, `cspell` CLI, CI)
├── .cspell/
│   └── project-words.txt  # project word list referenced by cspell.json
├── .github/
│   ├── dependabot.yml     # monthly PR for new major versions of the actions used in CI
│   └── workflows/         # CI: docker-yolobox.yml (multi-arch build + push),
│                          #     lint.yml (shellcheck, air + jarl, actionlint, cspell)
├── scripts/
│   ├── yolobox-doctor.sh  # OS-independent read-only diagnostic (run on the host)
│   └── yolobox-check.sh   # safety + functionality check of a running box (run inside a box)
└── yolobox/
    ├── Dockerfile         # the image definition
    ├── install_packages.R # R package set + PPM snapshot policy (run from the Dockerfile)
    ├── gitconfig          # system-wide git config (delta pager) → /etc/gitconfig
    ├── zshrc              # interactive shell config → /etc/zsh/zshrc.d/10-slds.zsh
    ├── zsh_aliases        # aliases sourced by zshrc → /etc/zsh/zsh_aliases
    ├── starship-extra.toml  # prompt overrides, merged with the base preset → /etc/starship.toml
    └── image-check.sh     # final build step: asserts the in-image contract (see *Checks*)
```

## Base image and user model

- Built **`FROM ghcr.io/finbarr/yolobox:latest`**, which already ships a baseline
  of dev tooling (bat, fd, fzf, gh, git, jq, nodejs/npm, ripgrep, vim, …). 
- The build runs as **`root`** (apt / pip / R installs); the final image restores
  the unprivileged **`yolo`** user so containers drop privileges by default.

## Building (autobuilt in CI)

You normally don't build this image by hand — it is built and published by
GitHub Actions in [`.github/workflows/docker-yolobox.yml`](.github/workflows/docker-yolobox.yml).
The workflow builds a **multi-arch** image (`linux/amd64` + `linux/arm64`) on
native runners (no QEMU) and pushes it to
**`ghcr.io/slds-lmu/slds-yolobox`**.

**Two-job pattern:** a matrix `build` job builds each architecture on its matching
native runner and pushes it *by digest only*; a `merge` job then stitches those
digests into one multi-arch manifest under the human-readable tags.

**Triggers:**

| event | what happens |
|-------|--------------|
| push to `main` touching `yolobox/**` or the workflow | build **+ push** |
| pull request to `main` (same path filter) | build **only** (no push — fail fast on either arch) |
| manual `workflow_dispatch` | build **+ push** (cached re-run; for a fully fresh rebuild use the weekly no-cache cron) |
| weekly cron (Sun 03:00 UTC) | **no-cache** rebuild + push (picks up the week's new R snapshot date) |

**One run at a time.** Runs on `main` (push, cron, manual) queue instead of
overlapping, so two builds can never move `:latest` at the same time, and the last
one to finish is always the newest. GitHub keeps only one *waiting* run: a newer one
replaces it, which is harmless because the newer run builds the newer commit. PR
runs only test, so a new push to the same PR cancels the outdated run.

**Checks.** Two kinds of tests run in CI:

- **Inside the build.** `install_packages.R` loads every baked R package and
  asserts OpenBLAS (see *Build-time smoke test*). The Dockerfile's **last step**
  runs `yolobox/image-check.sh` as the default user against the finished image:
  the user is `yolo`, the core tools (`claude`, `R`, `Rscript`, `node`, `npm`,
  `git`, `rg`, `jq`) and the CLIs this image adds (`cspell`, `defuddle`, `yq`,
  `quarto`, …) are on `PATH` **outside `$HOME`** (anything the build puts under
  `/home/yolo` is hidden by the home volume at runtime, although it works during
  the build), tesseract has its German language data, the system `python3` imports
  `httpx` and `smbclient` (package `smbprotocol`), `OPENBLAS_NUM_THREADS=1`
  and `LC_NUMERIC=C` are set, R still uses OpenBLAS after all later layers, and headless chromium
  starts via `chromote` and renders a page with `webshot2` (vistool's screenshot
  path; loading the packages alone doesn't prove that). Any failure fails the
  build, on both arches and on PRs, and also in a plain local `docker build`. The
  script stays in the image, so you can re-run it in a box:
  `sh /usr/local/share/slds-yolobox/image-check.sh`. It covers only what the image
  provides; what yolobox adds at launch (entrypoint, home volume, mounts) is
  checked in a running box by `scripts/yolobox-check.sh`.
- **Lint.** [`.github/workflows/lint.yml`](.github/workflows/lint.yml) runs four
  quick jobs on every push to `main` and every PR (no path filter, since cspell
  covers every file):
  - `shellcheck -S warning` on `scripts/*.sh` and `yolobox/*.sh`;
  - `air format --check` and `jarl check` on the R code (`install_packages.R`).
    air is the R formatter, with the same settings as the SLDS / mlr-org R repos
    ([`air.toml`](air.toml)); run `air format .` before committing an R change.
    jarl is the R linter;
  - `actionlint` on the workflows (it also runs shellcheck on their `run:` blocks);
  - `cspell` on every file in the repo except `LICENSE`, whole files, code
    included, in American English ([`cspell.json`](cspell.json)). Run
    `cspell lint --no-progress` from the repo root before committing (cspell is
    on `PATH` in the image). When it flags a legitimate word (a tool, package or
    variable name), add it to
    [`.cspell/project-words.txt`](.cspell/project-words.txt); otherwise fix the
    text.

  It is separate from the image build, so a lint-only change is checked in
  seconds and doesn't trigger the image build. The tools float with each run, so a
  new release can add a rule and flag code that passed before.

**Action updates.** The workflows reference each action by its major tag
(`actions/checkout@v7`, …). [Dependabot](.github/dependabot.yml) checks monthly
and opens one PR that bumps every action with a new major, so a deprecated
runtime (like Node 20, #27) shows up as a PR instead of as warnings on the runs.
It covers only the actions: the image's tools float or follow other repos (see
the *Reproducibility note* below). Read the release notes before merging, since a
major version can change inputs.

**Tags pushed.** Each published image gets up to three tags. Only the digest
never changes; every tag can move to a newer image in the cases below:

| tag | points at | when it moves |
|-----|-----------|---------------|
| `:latest` | the newest build from `main` | every build (push, cron, manual) |
| `:<git-sha>` | the image built by the **push** of that commit | only if that push run is re-run with "Re-run all jobs" (see below) |
| `:YYYY-MM-DD` | the **last** build of that day (UTC) | every further build on the same day |

- **`:<git-sha>` comes only from a push.** The weekly cron and a manual run
  rebuild whatever `main` is at that moment, often a commit that was already
  built. They update `:latest` and `:YYYY-MM-DD` but leave the sha tag alone, so
  `:<git-sha>` keeps pointing at the image from that commit's push (#26). As a
  consequence, a commit that changed nothing under `yolobox/` (no push build)
  has no sha tag, even though a later cron run built it.
- **Short sha.** The tag is the 7-character short sha. The image's
  `SLDS_IMAGE_REVISION` / `org.opencontainers.image.revision` hold the full
  40-character sha; the tag is its first 7 characters.
- **The one way a sha tag moves:** "Re-run all jobs" on a push run rebuilds
  the image and points the tag at the new one. Re-running only a failed `merge`
  job reuses the already-built images and doesn't change anything.
- **Manual run from another branch** (never used so far): it gets only the
  `:<git-sha>` tag, no `:latest` or date tag, and that sha tag moves on every
  further manual run of the same commit. Use it for testing only.
- **To pin one exact image for good, use its digest**, not a tag:
  `ghcr.io/slds-lmu/slds-yolobox@sha256:<digest>` (shown by
  `docker image inspect` or `yolobox-doctor.sh`). A tag is a pointer; only the
  digest names the content.

**Weekly refresh:** the cron rebuilds with `no-cache`, so apt / CRAN / PyPI / npm
updates actually flow into `:latest`. It runs on Sunday, right when the R snapshot
date moves forward (see *How the R snapshot date is chosen* below), so it is also
the build that first uses the new date; later builds that week reuse its cache. The
workflow never commits anything back to the repo. No secrets are needed; the
per-run `GITHUB_TOKEN` (read-only on the repo) is sufficient for ghcr.io pushes. A
weekly build can fail because an upstream server is down; `:latest` then stays at
the previous build. Once the server is back, repeat the build from the Actions tab:
open the failed run and choose "Re-run all jobs". This is again a `no-cache` build,
whereas "Run workflow" reuses the layer cache. Don't re-run it if `main` has had a
newer build since: a re-run builds the original commit and would move `:latest` back
to it.

**Layer cache:** builds reuse unchanged layers from a cache stored in the same
ghcr.io package, under the tags `:buildcache-linux-amd64` and
`:buildcache-linux-arm64`. These tags are build cache, not runnable images; don't
pull them. A comment-only change or a change near the end of the Dockerfile (e.g.
`image-check.sh`, a shell config) then builds in minutes; a change to
`install_packages.R` (or the weekly PPM date) rebuilds from the R layer on, with
texlive and the apt layers still cached. PR builds read the cache but don't write
it. The GitHub Actions cache isn't used: at about 7 GB per architecture the image
doesn't fit its 10 GB limit (#32).

**Updating Claude Code in the published image:** there is nothing image-specific
to do — Claude Code is inherited from the base `finbarr/yolobox` image as-is (no
reinstall, no version management; see *Claude Code* below). The image version
refreshes whenever the base image does, which a no-cache rebuild picks up (the
weekly cron, or a manual dispatch followed by the next cron). The in-box
self-updater is also left enabled, so a running box keeps itself current
independently of the image — version drift between image and box is allowed.

### Building locally 

```sh
docker build -t slds-yolobox yolobox
```

(No image-specific build args beyond the `SLDS_*` values CI passes; see *Image
provenance*. Those default to `unknown`, and an unset `SLDS_PPM_DATE` makes
`install_packages.R` apply the calendar rule itself, so a plain `docker build`
works. To rebuild against a specific R snapshot, pass
`--build-arg SLDS_PPM_DATE=YYYY-MM-DD`.)

## Diagnostics

Two complementary POSIX `sh` scripts in `scripts/` replace live-debugging a setup
by hand. Each prints a categorized `PASS`/`WARN`/`FAIL` report:

| script | run where | checks |
|--------|-----------|--------|
| `yolobox-doctor.sh` | on the **host** | the launch toolchain, `config.toml`, image identity, and the in-image contract (via a probe container) |
| `yolobox-check.sh` | **inside** a running box | what yolobox adds at launch: is the box *safe* for an agent with `--dangerously-skip-permissions`, and is it *functional* as a workspace |

Neither is a CI test; CI checks the image itself with `image-check.sh` (see
*Checks* above).

### Host: `scripts/yolobox-doctor.sh`

A single **OS-independent, read-only** diagnostic anyone can run to produce a
categorized `PASS`/`WARN`/`FAIL` report — instead of live-debugging the setup by
hand on each machine.

**Run it from the host.** The doctor has one mode: the host. That's where the launch
toolchain (`yolobox` binary, container runtime, `config.toml`) lives — and the
host is the only place that can see *all* of it. To check the things that exist
only *inside* the image, the doctor **reaches in itself** rather than asking you
to run it in a box: `docker image inspect` for image identity, and a throwaway
`docker run --rm` **probe container** for the in-image contract. (If it detects it
was started inside a box it says so and continues best-effort, but the meaningful
report is host-side.)

What it checks:

- **Host launch toolchain** — the `yolobox` binary (+ its own version via the
  `version` subcommand; note `yolobox --version` with dashes forwards to the
  harness and prints e.g. `2.1.170 (Claude Code)`, *not* yolobox's version),
  **Claude Code on the host** (`claude --version`, informational), and a reachable
  container runtime (off Linux, a reminder it must be in Linux-container/WSL2 mode).
- **Host config + state** — `config.toml` (image ref + mounts parsed, dumped
  verbatim), that each **mount source exists on the host** (a missing one mounts
  empty in-box), and **CRLF line endings** in the shell scripts (the classic
  Windows breakage — a `\r` in a script's shebang yields `bad interpreter`).
- **Docker image identity** — read straight from the host via `docker image
  inspect`: local digest, created time, OCI labels, and the baked `SLDS_*`
  provenance (the SLDS build revision/date, the R package snapshot date, and the
  upstream `finbarr/yolobox` base digest it was layered on; see *Image
  provenance* below).
- **In-image contract** (probe container) — runs the image's own
  `image-check.sh`, the same check the build runs as its last step (see *Checks*):
  user `yolo`, tools on `PATH` outside `$HOME`, `OPENBLAS_NUM_THREADS=1` and
  `LC_NUMERIC=C`, R on OpenBLAS, headless chromium. Each of its failures is a
  doctor `FAIL`; it also shows the Claude Code version in the image. This takes a
  few seconds (it starts R and chromium). An image without that script (built
  before December 2026, or not the SLDS image) gets a `WARN` to pull
  `:latest`. If the probe container fails (e.g. wrong-architecture image, runtime
  error, full disk) or returns no findings, that is itself a `FAIL`, followed by
  the first lines of the runtime's error output.

It then prints an inventory (informational, never affects the exit code) read from
the host `~/.claude`: the **Claude Code plugins** installed (name@marketplace +
scope) and their marketplaces, and the **skills** available to Claude Code —
standalone (`~/.claude/skills`) plus those bundled in the *currently-installed*
plugin versions. The plugin-skill scan reads only the installed `installPath`s
from the registry, **not** a blanket `plugins/cache` scan (which also holds every
stale cached version), and names each skill by its `SKILL.md` frontmatter `name:`.

```sh
sh scripts/yolobox-doctor.sh               # full host-side report
```

It is POSIX `sh` (runs under dash on WSL2-Ubuntu, bash on macOS, …) and exits
non-zero if any check fails. (It is not a CI test: it checks the host toolchain and
fails without the `yolobox` binary. CI checks the image with `image-check.sh`
instead; see *Checks* above.) It does not mutate
host state: the image check runs in a throwaway `docker run --rm` probe container
(ephemeral, auto-removed). Run it from the repo root so the host-side line-ending
check can find the scripts.

### In-box: `scripts/yolobox-check.sh`

The counterpart to the doctor: a live check of a **running box**, answering two
questions in one report — can an agent safely run with
`--dangerously-skip-permissions` in this box, and can it actually get work done?

**Run it inside a box, from the project directory the box was started in**
(it checks the box and project it runs in; from another project's box, call it
by its path under the read-only `~/cos` mount):

```sh
sh scripts/yolobox-check.sh                # full in-box report
```

It **refuses to run on the host** (`$YOLOBOX` empty → exit 2): its filesystem
tests deliberately try to write into the read-only mounts, which in a box hits a
read-only filesystem but on the host would touch real files. Nothing about a
particular user or machine is hardcoded: paths, mounts and sandbox settings come
from the yolobox manifest (`/run/yolobox/context.json`, override with
`$YOLOBOX_CONTEXT_FILE`), with live probes of `$PWD`/`$HOME` as fallback.

What it checks:

- **Containment (safety)** — identity and privilege, filesystem confinement (the
  project is writable, every read-only mount rejects writes, host dotfiles are
  invisible), credential isolation (no SSH agent or GPG secret keys), GitHub
  capability (whether the box's token can push to the project's repo, *measured*
  by a `git push --dry-run`, not assumed), network egress, and host isolation (no
  host Docker socket).
- **Functionality** — the tool stack (R with mlr3/tidyverse/vistool and a
  `pdflatex` build, so the run takes a while), git identity plus a test commit in a
  throwaway repo, Claude Code readiness (`claude` on `PATH`, `settings.json`
  valid, skills, OAuth token), an edit→build→run loop (node, C), environment and
  resources (disk, `sudo`), and persistence of `$HOME`.

Result levels and exit status:

- **`FAIL`** is reserved for a **broken containment boundary**, so a non-zero exit
  always means "unsafe — do not use `--dangerously-skip-permissions`".
- **`WARN`** is either a capability **open by design** (GitHub push, network
  egress) or a **functionality gap** (e.g. commits would fail, a tool is missing).
  Review them; tighten `gh_token` / network in `config.toml` if needed.
- **`INFO`** is neutral context.
- Exit **0** = no `FAIL` (warns allowed), **1** = at least one containment
  `FAIL`, **2** = run on the host or bad usage.

What it writes: short-lived probe files (a canary in the project directory, temp
dirs for the git, LaTeX and build tests), all removed again, and one file it
**leaves behind on purpose**: the persistence marker `~/.yolobox-check.persist` in
the box's `$HOME` (skipped in `--scratch` mode). On the next launch it reports
whether the marker survived, i.e. whether the home volume persists. The GitHub and
egress checks need network; without it they report undetermined/restricted
instead of failing.

## What's installed

The Dockerfile is organized into commented `RUN` blocks. In order:

1. **CLI / shell tooling** — locales, procps, aggregate, tmux, parallel, bc,
   bats + shellcheck, xz-utils, dtrx, sqlite3, graphviz, git-lfs, git-delta,
   zoxide, tealdeer, hyperfine, plus a C/C++ dev kit (clang/clangd/clang-tidy,
   gdb, valgrind, cppcheck, ccache).
2. **Native dev libraries** — the `-dev` headers needed to compile R/Python
   packages with native code (libcurl, libxml2, fontconfig, freetype, GDAL, GLPK,
   Eigen, …), plus `libmagick++-dev` for the R `magick` package (a `vistool` dep).
3. **Headless Chromium** — `chromium` from the xtradeb PPA (multi-arch amd64+arm64),
   for the R `webshot2`/`chromote` stack used by `vistool`; `CHROMOTE_CHROME` points
   at it. See *R packages* for why this PPA (and not apt/Google Chrome).
   Chromium always runs with **`--no-sandbox`** (a drop-in in `/etc/chromium.d/`):
   its own sandbox needs user namespaces, which the container blocks, and
   chromote adds the flag itself only when it detects Docker (`/.dockerenv`), not
   under podman or Apple `container`. The container is the security boundary.
4. **LaTeX / document toolchain** — pandoc, tidy, qpdf, poppler-utils,
   imagemagick (CLI), tesseract OCR with German language data, file, lmodern,
   `texlive-full`, plus **`quarto`** (Posit's publishing system, installed from
   its multi-arch GitHub-release `.deb`; renders `.qmd`/Rmd via the bundled
   pandoc + this LaTeX stack), and a standalone **`typst`** (modern markup-based
   typesetter; static musl binary from its GitHub release).
5. **R** — current R from the CRAN apt repo, linked against multi-threaded
   **OpenBLAS** (`libopenblas0-pthread`, picked up via update-alternatives;
   **one BLAS thread by default** via `OPENBLAS_NUM_THREADS=1` — see *OpenBLAS
   threads* below for why and how to use more; results can differ in the last
   digits from the reference BLAS — see *OpenBLAS and numerical differences*
   below), then packages via `install_packages.R` (see *R packages* below).
6. **Python** — no global library stack; isolated `uv` tools: `copier`, and
   `ansible-core` (the Ansible controller, so `make deploy` in the wintermute-vms
   repos works without their `install-prerequisites.sh` venv) with the
   `ansible.posix`, `community.general` and `community.docker` collections baked
   into `/usr/share/ansible/collections`, and `mkdocs` with **Material for
   MkDocs** (so the chair intranet, `slds-lmu/wintermute-intranet`, can be built
   with `mkdocs build --strict` in the box; `mkdocs-material` is **pinned** to the
   intranet builder's version via the `MKDOCS_MATERIAL_VERSION` build arg — bump
   it when the intranet bumps `squidfunk/mkdocs-material`), and `ruff` (Python
   linter, which `make verify` in the wintermute-vms repos needs), and `openstack`
   (OpenStack client, for wintermute-gpu). Exception: the libraries `httpx` and
   `smbprotocol` are installed for the system `python3`, because scripts in
   wintermute-gpu import them (see *Python packages* below).
7. **Tooling binaries** — `air` (R formatter) and `jarl` (R linter, built on air —
   same cargo-dist installer), `starship` prompt, `yq`, `gitleaks` (secret
   scanner for git repos/files), `glow`, `gh-dash` (terminal dashboard for
   GitHub PRs/issues; run it as **`gh-dash`** — it ships as a plain binary, not a
   gh extension, so `gh dash` only works after a one-time per-user
   `gh alias set --shell dash 'gh-dash "$@"'`), `tofu` (OpenTofu, for `make
   verify` in wintermute-vms `gpu/`; **pinned** via the `TOFU_VERSION` build arg
   to the version wintermute-vms CI uses, bump it when that repo bumps its
   `TOFU_VERSION`; the download is checked against the release's SHA256SUMS),
   plus `cspell` (source-code-aware spell
   checker) and `defuddle` (extracts a web page's main content as clean
   HTML/Markdown), both installed as npm global CLIs into `/usr/local`. The base
   image sets npm's global prefix to `~/.npm-global`, which the home volume
   hides at runtime, so the Dockerfile overrides the prefix for these two
   installs only. `npm install -g` inside a box still goes to `~/.npm-global`.
8. **Claude Code** — *not* installed or customized here; inherited from the base
   image as-is. No launch shim, no host↔box bridge, no version check, and the
   self-updater is left enabled (version drift allowed); see *Claude Code* below.
9. **Shell environment** — zsh + autosuggestions + syntax-highlighting, fzf
   shell-integration, git wiring in `/etc/gitconfig`.
   
   Also wired up in the interactive shell:
   - **Aliases** (`/etc/zsh/zsh_aliases`): `R` = `R --no-save
     --no-restore-data --quiet` (quiet REPL startup), `ll`/`la`, human-readable
     `du`/`df`, `mkdir -p`, and colorized `ls`/`grep`.
   - **`EDITOR` / `VISUAL` = `vim`** — honored by git, crontab, sudoedit, etc.
   - **`LC_NUMERIC=C`** — forces `.` as the decimal separator for R / scripts
     regardless of `LANG`. Set both as a Docker `ENV` (so non-interactive `Rscript`
     / cron inherit it) and re-exported in the zsh config.
   - **`~/.local/bin` prepended to `PATH`** — user-scope installs (`uv tool`, pipx,
     ad-hoc scripts) win over their system equivalents.

> **Reproducibility note.** Only the R package set is date-pinned (PPM snapshot,
> recorded in the image as `SLDS_PPM_DATE`).
> The non-R binaries fetched from upstream releases — `yq`, `air`, `jarl`,
> `starship`, `glow`, `quarto`, `typst`, `gitleaks`, `gh-dash`, `ansible-core` (+ its Galaxy
> collections), `ruff`, `openstack`, `httpx`, `smbprotocol`, and the `cspell` / `defuddle` npm CLIs — all pull `@latest` /
> `releases/latest`, so their versions float with each (no-cache) rebuild. Two
> deliberate exceptions: `mkdocs-material` is pinned (`MKDOCS_MATERIAL_VERSION`) to
> match the intranet's production builder (`mkdocs` and Material's other deps still
> float within its constraints), and `tofu` is pinned (`TOFU_VERSION`) to match
> wintermute-vms CI. Claude Code is not fetched here at all (inherited from
> the base image, self-updater left enabled), so the *image's* version moves only
> when the base image does — but a running box may self-update past it. The weekly
> no-cache cron re-resolves the floating tools above.

### Image provenance

Because the image's tags float (`:latest`) and the `FROM` base is itself a moving
`:latest`, the image would otherwise record nothing about *which* commit built it
or *which* base it was layered on. The Dockerfile's final layer stamps that
provenance in, supplied by CI as build-args (defaulting to `unknown` so a plain
`docker build yolobox` still works):

| field | meaning | exposed as |
|-------|---------|------------|
| `SLDS_IMAGE_REVISION` | git commit (`github.sha`) the image was built from | env + `org.opencontainers.image.revision` |
| `SLDS_IMAGE_CREATED` | RFC3339 build timestamp | env + `org.opencontainers.image.created` |
| `SLDS_BASE_IMAGE` | upstream base ref (`ghcr.io/finbarr/yolobox:latest`) | env + `org.opencontainers.image.base.name` |
| `SLDS_BASE_DIGEST` | that base's **immutable digest**, resolved once at build time | env + `org.opencontainers.image.base.digest` |
| `SLDS_PPM_DATE` | the PPM snapshot date the R packages were installed from (see *How the R snapshot date is chosen*) | env only (no OCI key exists for it) |

Each value is baked as an `ENV` (so it's readable from *inside* a container, which
has no runtime to inspect its own image, e.g. `env | grep SLDS_`), and all but
`SLDS_PPM_DATE` also as an OCI `LABEL`. Both are readable from outside via
`docker image inspect`. Commit plus PPM date reproduce the R package set:
check out `SLDS_IMAGE_REVISION` and build with
`--build-arg SLDS_PPM_DATE=<that date>`. `yolobox-doctor.sh`
surfaces them in its *Docker image* section by inspecting the configured image ref
on the host. The base digest and the PPM date are resolved once in CI's `prepare`
job and shared by both arch legs, so every per-arch image carries identical
provenance.

## R packages — repository policy and date pin

We ship a curated stack of R packages (the mlr3 ecosystem, the tidyverse, and the
plotting / EDA / learner / dataset packages the SLDS lectures use), installed by
**`install_packages.R`** using `pak` and PPM, as pre-compiled noble binaries from a
**date-pinned snapshot** (`…/noble/<DATE>`). The date is not stored in git; it
follows a calendar rule (see *How the R snapshot date is chosen* below). The script
builds the PPM URL once, as `ppm_url`, and every repo setting uses it, so all
packages resolve against the same snapshot.

**One documented exception to PPM-only.** Two packages the lectures use are not on
CRAN/PPM, so they can't come from the date-pinned snapshot. They install in a
**separate, clearly-marked step at the end of `install_packages.R`**, from different
non-PPM sources:

- **`mlr3extralearners`** — from the **mlr-org r-universe**, installed via `pak`.
- **`vistool`** — **not on any r-universe**; only the GitHub repo exists, so it is
  built from **GitHub source** (`slds-lmu/vistool`), installed via **`remotes`**
  (not `pak`). `pak` extracts GitHub zipballs through a code path that loads R6 from
  its own private library, whose lazy-load DB is corrupt in this image — so `pak`
  fails deterministically when packaging vistool. `remotes` uses base R's
  download/unzip/`R CMD INSTALL`, sidestepping pak's private library entirely. It
  fetches the repo's **archive tarball** (`github.com/slds-lmu/vistool/archive/HEAD.tar.gz`,
  i.e. the default branch's current commit) via `remotes::install_url`, *not*
  `install_github`: the latter goes through the GitHub REST API, whose 60
  requests/hour limit for callers without a token shared CI runner IPs exhaust
  (HTTP 403, #12); the archive download is not an API call, so the build needs
  no GitHub token. Its two system deps are both
  installed in the Dockerfile: **`libmagick++-dev`** (for `magick`, linked at load
  time) and **`chromium`** from the **xtradeb PPA** (for `webshot2`/`chromote`, which
  rasterize htmlwidgets/plotly via a headless browser), with `CHROMOTE_CHROME`
  pointing at `/usr/bin/chromium`. xtradeb is used because it's the only real
  chromium `.deb` that is multi-arch (amd64 + arm64) on noble — Ubuntu's apt
  chromium is a snap stub and Google Chrome has no arm64 build. Like vistool, this
  PPA floats outside the PPM date pin.

Trade-off: these sources have no date pin, so unlike everything else these two
**float** with each rebuild. Everything in the main `pkgs` list stays strictly
PPM-only and date-pinned.

**Build-time smoke test.** Being *installed* doesn't prove a package works: pak
installs PPM binaries without loading them, so one that needs a missing shared
library would only fail at `library()` time in a user's box. The end of
`install_packages.R` therefore **loads every baked package** (all of `pkgs` plus
the two extras above), each in its own fresh `Rscript`, and fails the build listing
every package that doesn't load. It also asserts that R's BLAS and LAPACK are
**OpenBLAS** (see *OpenBLAS and numerical differences* below).

### How the R snapshot date is chosen

**Rule: the Sunday of the current week (UTC) minus 7 days.** CI's `prepare` job
computes it for every build and passes it as the `SLDS_PPM_DATE` build-arg;
`install_packages.R` applies the same rule itself when the arg is unset (plain local
build). Consequences:

- Every build in the same week uses the **same** snapshot, and the date only moves
  **forward**, so a later build can never fall back to older R packages.
- The 7-day lag is well past PPM's publication delay, so the snapshot is complete.
- Nothing is bumped or committed: there is no date to edit in git. The date an
  image actually used is recorded in it as `SLDS_PPM_DATE` (shown by
  `yolobox-doctor.sh`, or `env | grep SLDS_PPM_DATE` in a box).
- To build against a specific snapshot (reproduce an old image, or test a date),
  pass `--build-arg SLDS_PPM_DATE=YYYY-MM-DD`; the script rejects anything that
  isn't a valid date.

Earlier images stored the date in `install_packages.R` and had CI commit a weekly
bump back to `main`; that was replaced by the calendar rule (#18, #20).

### Per-project R packages

The baked package set above is a *shared* system library for ad-hoc use. A project
that needs its **own** extra R packages bakes them into a **derived image** via a
`.yolobox.Dockerfile` fragment — the R analogue of the `uv pip install` fragment
under *Per-project customization*. yolobox builds and caches the derived image on
top of this base, so the packages are preinstalled at container start.

Install with `pak` (already on the image) and pin `repos` to a **date-stamped PPM
snapshot**, exactly as the image's own `install_packages.R` does — that gives
reproducible, pre-compiled noble binaries instead of source compiles:

```dockerfile
# .yolobox.Dockerfile
USER root
RUN Rscript -e 'options(repos = c(PPM = "https://packagemanager.posit.co/cran/__linux__/noble/<DATE>")); pak::pak(c("pkgA", "pkgB"))'
USER yolo
```

Notes:

- **`USER root` is required.** The fragment otherwise runs as `yolo`, which cannot
  write the system library (`/usr/local/lib/R/site-library`, owned by root), and a
  user library under `$HOME` would be hidden at runtime by the home volume. End
  with `USER yolo` so the box still drops privileges. See *Per-project
  customization* → *How the fragment runs*.

- **Pin the date** (`noble/<DATE>`, e.g. `noble/2026-06-21`) for reproducibility;
  using `noble/latest` would let versions float with every rebuild. See *R packages
  — repository policy and date pin* above for the rationale. To match the base
  image's own snapshot, use the date in `SLDS_PPM_DATE` (see *Image provenance*).
- **Native builds already work** if a package has no PPM binary: the image ships the
  `-dev` headers (see *What's installed*), so a source compile succeeds — staying on
  PPM binaries just avoids it.

### OpenBLAS and numerical differences

R's BLAS/LAPACK is **multi-threaded OpenBLAS**, not the reference implementation
(since #5; the reference `libblas3` / `liblapack3` are still installed, just not
selected). Check what a session uses with `sessionInfo()` (the `BLAS:` / `LAPACK:`
lines).

**What changes.** Results of matrix operations (`%*%`, `crossprod`, `solve`,
`qr`, `lm`, …) can differ **in the last digits** from images built before #5,
from the reference BLAS, and from other machines. OpenBLAS also picks
CPU-specific kernels at runtime, and a threaded computation can depend on the
number of BLAS threads (one by default in this image, see *OpenBLAS threads*
below). For almost all work this is irrelevant, but it becomes visible when you:

- regenerate lecture figures or printed numeric output and diff against the
  committed version,
- compare floating-point results exactly in tests (use a tolerance, e.g.
  `all.equal()` / `testthat::expect_equal()`, rather than `identical()`),
- compare results across images built before and after #5.

**Getting stable numbers.**

- **Same results from run to run on one machine:** keep the thread count fixed.
  The image's default of one thread already does that; if you raise it, raise it
  to the same number every time. This does **not** make the numbers match the
  reference BLAS or a different CPU.
- **Exactly the old (reference BLAS) numbers:** switch the system back to the
  reference BLAS. This needs root (`sudo` works in the box), affects only R
  processes started afterwards, and lasts only until the box is relaunched (the
  container filesystem outside `/home/yolo` is ephemeral):

  ```sh
  a="$(uname -m)-linux-gnu"   # x86_64-linux-gnu or aarch64-linux-gnu
  sudo update-alternatives --set "libblas.so.3-$a"   "/usr/lib/$a/blas/libblas.so.3"
  sudo update-alternatives --set "liblapack.so.3-$a" "/usr/lib/$a/lapack/liblapack.so.3"
  # back to OpenBLAS:
  sudo update-alternatives --auto "libblas.so.3-$a"
  sudo update-alternatives --auto "liblapack.so.3-$a"
  ```

### OpenBLAS threads

OpenBLAS can spread one matrix operation over several CPU cores. Left alone, it
uses **all** cores the container sees, in **every** R process. That clashes with
the parallelism mlr3 workloads already have: 8 `future` / `mclapply` workers on
8 cores, each also running 8 BLAS threads, means 64 threads fighting over 8 cores,
and the run can end up *slower* than with the reference BLAS (#8).

So the image sets **`OPENBLAS_NUM_THREADS=1`** (a Docker `ENV`, so every process
inherits it): each R process does its matrix math on one core, and parallel
workloads behave as before #5.

To get the multi-core speedup for a single matrix-heavy process, opt in:

- **For one run**, set it in the shell *before* R starts:
  `OPENBLAS_NUM_THREADS=8 Rscript script.R`.
- **Inside a running R session**, with the pre-installed `RhpcBLASctl`:
  `RhpcBLASctl::blas_set_num_threads(8)` (and back with `(1)`).

`~/.Renviron` and `Sys.setenv()` do **not** work for this: OpenBLAS reads the
variable once, when R loads it at startup, which is before R reads `.Renviron`.

## Python and Python packages

**Python version.** We don't install Python ourselves: the system interpreter is
whatever Ubuntu noble ships (currently **3.12**), inherited from the base image.
Projects that need a specific (or newer) version pick
it per-project with `uv` (`uv venv --python <X>`, `.python-version`).

The image **does not ship a global scientific Python stack.**
Instead, projects create their own pinned environments — a per-project `uv` venv, or a `.yolobox`
Dockerfile fragment (see *Per-project customization* below).
The only libraries installed for the system `python3` are `httpx` and
`smbprotocol` (with their dependencies), for scripts in wintermute-gpu; their
versions float.

## Claude Code

This image **inherits Claude Code from the base `finbarr/yolobox` image as-is and
adds nothing on top of it.** There is no reinstall, no launch shim, no host↔box
session/memory/history bridge, and no host/image version check. (Earlier versions
of this image shipped all of that via a `claude-launch-shim.sh`; it was removed in
favor of full isolation.)

This image makes **no** Claude-level customization at all — not even pinning the
version. The in-box self-updater is **left enabled**, so a running box keeps Claude
Code current on its own. Note the consequence: `/home/yolo` is a persistent volume
(see below), so a self-update drops a versioned binary there and repoints
`~/.local/bin/claude` at it — from then on the in-box `claude` floats with that
volume and may differ from the version the image baked in. **Version drift between
image and box is explicitly allowed.** If you ever want to pin Claude Code to the
image's version instead, add `ENV DISABLE_AUTOUPDATER=1` to the Dockerfile.

**Isolation is configured host-side, not in this image.** Whether the box receives
any host Claude state at all is governed by the yolobox `config.toml` (managed in
the sysadmin repo):

- **`claude_config = false`** — the box starts with a clean Claude install: no host
  `~/.claude` is copied in, so you log in once per session and have no host config
  or plugins in-box. This is the intended fully-isolated mode.
- **`claude_config = true`** (the base default) — yolobox's entrypoint copies the
  host `~/.claude` into the box **one-way** at boot (a dead snapshot: box-side
  changes do **not** flow back and are lost on teardown). This image no longer adds
  any two-way bridge on top of that snapshot.

**Login.** Because nothing bridges credentials, the box logs in per session. For
unattended/`-p` use, forward a long-lived `CLAUDE_CODE_OAUTH_TOKEN`
(`claude setup-token`) — note it satisfies headless runs but interactive launches
may still show the login picker until onboarding is completed once. (A fresh
interactive `/login` rotates your subscription's OAuth grant, so logging into a
second box can log the first out; the token avoids that.)

## Persistent volume

**`/home/yolo` is a persistent volume**, mounted by yolobox at runtime. It
survives container restarts *and* relaunches onto a freshly-pulled image; the
rest of the container filesystem is ephemeral and resets every launch. So any
state under `$HOME` carries over between sessions — shell history, dotfiles you
create, and tool databases such as **zoxide**'s (`~/.local/share/zoxide/db.zo`,
which is why `z` keeps learning across runs).
The flip side: this empty volume **shadows any dotfile baked into the image**
at `/home/yolo`, which is why our shell/prompt config is installed under `/etc`
instead (see *What's installed → Shell environment*).

> **Note — Claude Code state is the exception.** Claude's `~/.claude` is **not**
> governed by this volume: under `claude_config=true` the entrypoint re-snapshots
> it from the host on every boot (a one-way copy), and under `claude_config=false`
> the box starts with a clean install. Either way, box-side Claude state is *not*
> persisted by `/home/yolo` and does not flow back to the host — this image adds no
> bridge (see *Claude Code* above). The Claude *binary*, however, **is** subject to
> the volume: the self-updater is left enabled, so a self-updated
> `~/.local/bin/claude` persists on `/home/yolo` and can run a different version
> than the image baked in (version drift is allowed; see *Claude Code* above).

## Per-project customization (downstream users)

You do **not** need to fork this image to add a few project-specific tools.
yolobox reads a per-project **`.yolobox.toml`** with a `[customize]` section and
builds a cached *derived* image on top of this base:

| field | purpose |
|-------|---------|
| `packages = ["pkg", ...]` | extra **apt** system packages (also `--packages` on the CLI) |
| `dockerfile = ".yolobox.Dockerfile"` | a Dockerfile fragment for anything apt can't express |
| `image = "..."` | point at a fully custom base image |

**How the fragment runs.** yolobox pastes the fragment verbatim after its own
`FROM <this image>` (plus the `packages` apt step, if any) and builds it with the
project directory as build context, so `COPY` can pick up project files. It does
**not** switch users around the fragment, so the fragment runs as **`yolo`** —
the user this image ends with. Two consequences:

- **System-wide installs need `USER root`.** As `yolo` you cannot write the
  system R library (`/usr/local/lib/R/site-library`), Python's `site-packages`,
  or `/usr/local/bin`. Wrap such steps in `USER root` … `USER yolo`, and always
  **end the fragment with `USER yolo`**, or every box of the project would run as
  root.
- **Don't install into `$HOME` in the fragment.** At runtime the persistent
  `/home/yolo` volume is mounted over the image's home (see *Persistent volume*),
  so anything the build put there is invisible in the box.

There is no native Python/pip field, so **project-specific Python deps go through
a Dockerfile fragment**. Since `uv` is already on `PATH`, one `RUN` line does
it — pin with `--exclude-newer <DATE>` for reproducibility:

```dockerfile
# .yolobox.Dockerfile
USER root
RUN uv pip install --system --break-system-packages --exclude-newer <DATE> <project-packages>
USER yolo
```

`--break-system-packages` is needed because the image keeps Ubuntu's PEP 668
"externally managed" marker on the system Python, so `uv` refuses a plain
`--system` install. It's safe here: the packages go into
`/usr/local/lib/python3.12/dist-packages`, which apt never writes to, so no
apt-owned file is overwritten (an apt-installed module of the same name is merely
shadowed). If you'd rather keep the system Python untouched, create a venv at a
fixed path outside `$HOME` instead (e.g. `uv venv /opt/venv`, install with
`uv pip install --python /opt/venv/bin/python …`, then
`ENV PATH=/opt/venv/bin:$PATH`).

See the upstream docs at <https://yolobox.dev/customizing> for the full
customization, rebuild, and upgrade behavior.

## Running multiple boxes at once (concurrency)

Nothing stops you from opening **several boxes at the same time** — different
terminals, different projects, or even two boxes pointed at the *same* directory.
With this image's isolated Claude model (no host↔box bridge; see *Claude Code*
above), the picture is much simpler than it used to be: **boxes no longer share
live Claude sessions, per-project memory, or prompt history** with each other or
with the host. Each box's `~/.claude` is container/volume state only — a one-way
boot snapshot under `claude_config=true`, or a clean install under
`claude_config=false` — and box-side changes are never mirrored out.

What concurrent boxes *can* still share is **not** Claude-specific:

- **The working tree.** If yolobox mounts the same host project directory into two
  boxes (the default, non-fork mount), two autonomous agents edit the same files
  concurrently — the ordinary lost-update / half-written-file / git-index race,
  amplified by both sides acting on their own. This is not Claude-specific (two
  humans hacking the same checkout hit it too), but two agents make it more likely.
  Isolate with **fork mode** or a **git worktree** if both will edit heavily.
- **The persistent `/home/yolo` volume.** yolobox uses one global `yolobox-home`
  named volume for every box, so if it attaches that volume to more than one running
  container at once, container-local state there — shell history, the zoxide db, and
  `~/.claude` itself (which lives on this volume) — is shared live and unlocked
  between the simultaneous boxes. This is a property of the yolobox volume, not of
  this image. If you want two boxes fully isolated from each other, run one in
  **`--scratch`** (ephemeral home) or use **fork mode**.

**Rule of thumb:** concurrent boxes on *different* projects — go ahead. Two boxes
on the *same* project — fine too, but the shared working tree (and, if attached to
both, the shared home volume) are the things to watch; isolate the tree with fork
mode or a git worktree if both agents will edit heavily. The old bridge-era hazards
(shared session transcripts, a shared `MEMORY.md` index, resuming one session from
two boxes) no longer apply here, because nothing bridges that state anymore.


## License

This repository's files (Dockerfile, scripts, configs, docs) are under the
[MIT License](LICENSE). The software installed into the image keeps its own
licenses; the upstream `finbarr/yolobox` base is MIT as well.
