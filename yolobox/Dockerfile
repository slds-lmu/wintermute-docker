# Dockerfile — builds the slds-yolobox image: the SLDS data-science / dev
# sandbox, layered on the upstream ghcr.io/finbarr/yolobox base.
#
# Built and pushed by CI for linux/amd64 + linux/arm64
# (.github/workflows/docker-yolobox.yml) as ghcr.io/slds-lmu/slds-yolobox.
# Build context is this directory; besides this file the build reads
# install_packages.R (R packages), gitconfig, zshrc, zsh_aliases,
# starship-extra.toml (shell / git config) and image-check.sh (final check).
# Must build with a plain `docker build` (legacy builder, no buildx features).
# User-facing overview of what is installed: README.md, "What's installed".

FROM ghcr.io/finbarr/yolobox:latest

# Upstream image runs as the unprivileged `yolo` user; switch to root for the
# apt / R / uv / npm installs below. Restore the default user at the end.
USER root

# Run every RUN below under bash with `pipefail` (issue #15). The default
# /bin/sh is dash, which has no pipefail, so in `curl … | sh` / `curl … | tar`
# a failed download was invisible: the pipe's status is that of the LAST
# command, and `sh` happily runs an empty script. With pipefail the RUN fails
# when ANY command in a pipe fails. All pipes in this file read their input to
# the end (sh, tar, gpg --dearmor, sed), so none can trip pipefail via SIGPIPE.
# SHELL is a classic Dockerfile instruction (no buildx needed). It is reset to
# the default at the very end, because SHELL is inherited by derived images and
# downstream .yolobox.Dockerfile fragments should keep the normal shell.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# apt network robustness: retry each failed download up to 5 times and wait up
# to 120 s for a slow mirror (Acquire::http::* also covers https sources). This
# is a no-cache build that downloads thousands of .debs (texlive-full alone pulls
# ~3000), so one transient mirror hiccup would otherwise fail the whole build.
# Written FIRST so that every apt-get below uses it (issue #23 — it used to sit
# in the LaTeX block, leaving the three apt blocks before it without retries).
# The file stays in the image, so in-box `sudo apt-get` and the `packages = [...]`
# step of derived (.yolobox.toml) images get the same settings.
RUN printf '%s\n' \
        'Acquire::Retries "5";' \
        'Acquire::http::Timeout "120";' \
        > /etc/apt/apt.conf.d/80-retries

# curl network robustness (same reason): EVERY `curl` in this file passes
# `--retry 3`, i.e. up to 3 retries with backoff on transient failures (timeouts,
# HTTP 408/429/5xx). Permanent errors such as a 404 still fail at once (with -f).
# There is no system-wide curl config to set this once, so keep the flag on any
# curl you add. Limits: for `curl … | sh` installers it covers only fetching the
# installer script, not the downloads the script then makes itself.

# Install system packages.
#
# NOTE on what NOT to (re-)install here: the upstream ghcr.io/finbarr/yolobox
# already ships a baseline of dev tooling, including:
#   bat, build-essential, cmake, eza, fd-find, fzf, gh, git, gnupg, htop, jq,
#   less, nano, nodejs (+ npm), openssh-client, ripgrep, rsync, sudo, tree,
#   unzip, vim, zip.
# We intentionally do NOT re-list those — apt would no-op, but listing them
# would falsely imply ownership and bloat the diff against upstream. Anything
# below is either missing from upstream or something we want to pin/own here.
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Locale data. The system default stays C.UTF-8 (inherited LANG/LC_ALL); we
    # additionally GENERATE en_US.UTF-8 below so it is AVAILABLE for tools/users
    # that explicitly request it (e.g. `LANG=en_US.UTF-8 some-cmd`), without
    # making it the default. Generating an ungenerated locale would otherwise
    # fail at use time with "Cannot set LC_* to default locale".
    locales \
    # Extra shell utilities
    procps \
    aggregate \
    tmux \
    parallel \
    bc \
    # ---- shell dev / testing ----
    # bats: Bash Automated Testing System — TAP-style test runner. /usr/bin/bats.
    bats \
    # shellcheck: static analysis for shell scripts (pairs with bats).
    shellcheck \
    # ---- archive / transfer / extraction ----
    # xz-utils: .xz / .lzma support (tar -J).
    xz-utils \
    # dtrx: "do the right extraction" — one command for any archive format.
    dtrx \
    # ---- inspection / DB / diagrams ----
    # sqlite3: lightweight DB CLI for inspection.
    sqlite3 \
    # graphviz: dot/neato — used by R/Python doc pipelines (DiagrammeR, etc.).
    graphviz \
    # ---- git ergonomics ----
    # git-lfs: large-file storage support for git (needed by some repos).
    git-lfs \
    # git-delta: side-by-side syntax-highlighted pager for git diff / log / show.
    # Wired in /etc/gitconfig below so all users get it without per-user setup.
    git-delta \
    # ---- modern CLI ergonomics ----
    # zoxide: smart `cd` replacement. Shell integration added in zshrc.
    zoxide \
    # tealdeer: fast Rust client for tldr-pages (three-line CLI summaries).
    # First run: `tldr -u` to fetch the page cache.
    tealdeer \
    # hyperfine: command-line benchmarking with warmups and statistics.
    hyperfine \
    # NOTE: glow is NOT in Ubuntu 24.04 noble's repos (added in 25.04). It is
    # installed from Charm's official apt repo in a later RUN block.
    # ---- C/C++ scientific dev kit ----
    # build-essential + cmake come from upstream. We add the analysis / debug
    # tooling that's typically needed for native R/Python extension work.
    clang \
    clangd \
    clang-tidy \
    ccache \
    gdb \
    valgrind \
    cppcheck \
    && locale-gen en_US.UTF-8 \
    # Symlinks for Ubuntu's renamed binaries so the canonical names work:
    #   /usr/bin/fdfind  (fd-find package) -> fd
    #   /usr/bin/batcat  (bat package)     -> bat
    # `ln -sf` is idempotent in case upstream ever adds these symlinks.
    && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
    && ln -sf /usr/bin/batcat /usr/local/bin/bat \
    && rm -rf /var/lib/apt/lists/*

RUN apt-get update && apt-get install -y --no-install-recommends \
    libcurl4-openssl-dev \
    libxml2-dev \
    libfontconfig1-dev \
    libharfbuzz-dev \
    libfribidi-dev \
    libfreetype6-dev \
    libpng-dev \
    libtiff5-dev \
    libjpeg-dev \
    libgit2-dev \
    zlib1g-dev \
    libeigen3-dev \
    libx11-dev \
    libglpk-dev \
    libudunits2-dev \
    libhiredis-dev \
    libproj-dev \
    libprotobuf-dev \
    libgdal-dev \
    # libmagick++-dev: ImageMagick C++ headers + runtime libs for the R `magick`
    # package, a hard dependency of `vistool` (installed from GitHub in
    # install_packages.R). magick dynamically links libMagick++ at namespace-load
    # time, so without this `library(vistool)` fails with a shared-object error.
    libmagick++-dev \
    # gsfonts: Ghostscript/URW base fonts — magick's declared SystemRequirements.
    # A soft dep (magick loads without it), but it's what ImageMagick falls back to
    # for PostScript/PDF text rendering. pak used to auto-install it as part of the
    # vistool solve; since vistool now installs via `remotes` (which does NOT
    # resolve system requirements), we install it explicitly here to keep parity.
    gsfonts \
    && rm -rf /var/lib/apt/lists/*

# Headless Chromium for the R webshot2/chromote stack, which `vistool` uses to
# rasterize htmlwidgets/plotly to static images. This is a runtime-only dep: vistool
# loads without it, but the screenshot feature launches a browser on demand.
#
# Why this PPA and not apt/Chrome: Ubuntu noble ships no usable chromium .deb
# (`chromium`/`chromium-browser` are snap stubs that don't run in a container), and
# Google Chrome has no arm64 Linux build — either would break our multi-arch build.
# The xtradeb PPA publishes a real chromium .deb for BOTH amd64 and arm64 on noble,
# so it is the one apt-native multi-arch option. As a third-party source it floats
# outside the PPM date pin (same caveat as vistool itself). We do NOT install
# chromium-driver: chromote drives the browser over the DevTools protocol, not via
# chromedriver. CHROMOTE_CHROME pins the binary so chromote skips auto-discovery.
#
# --no-sandbox (#25): Chromium's own sandbox needs unprivileged user namespaces,
# which the container's default confinement (seccomp/AppArmor) blocks, so
# chromium exits with "No usable sandbox!" (verified in a box). chromote only
# adds --no-sandbox when it detects Docker via /.dockerenv, which podman, Apple
# `container` and BuildKit RUN steps don't create. So we set the flag in
# chromium itself: the xtradeb /usr/bin/chromium wrapper sources every file in
# /etc/chromium.d/ before launching, and this drop-in appends --no-sandbox to
# CHROMIUM_FLAGS for every caller (chromote, webshot2, quarto, a direct call) on
# every runtime. The container is the security boundary; chromote already does
# the same under Docker.
RUN apt-get update \
    && apt-get install -y --no-install-recommends software-properties-common \
    && add-apt-repository -y ppa:xtradeb/apps \
    && apt-get update \
    && apt-get install -y --no-install-recommends chromium \
    # software-properties-common was only needed to run add-apt-repository; purge
    # it and its now-orphaned python3-* deps so they don't bloat the final image.
    # The PPA list + key it wrote (under sources.list.d/ and trusted.gpg.d/)
    # persist, so chromium stays installable in derived images / at runtime; and
    # chromium itself is manually installed, so --auto-remove won't touch it.
    && apt-get purge -y --auto-remove software-properties-common \
    && rm -rf /var/lib/apt/lists/* \
    # The --no-sandbox drop-in (see the block comment above). "zz-" sorts it after
    # the package's own drop-ins (default-flags, dev-shm, extensions).
    && printf '%s\n' \
       '# slds-yolobox (#25): chromium sandbox is unusable in the container; the' \
       '# container is the boundary. Sourced by /usr/bin/chromium.' \
       'export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --no-sandbox"' \
       > /etc/chromium.d/zz-slds-no-sandbox \
    && chromium --version
ENV CHROMOTE_CHROME=/usr/bin/chromium

# LaTeX / document toolchain. texlive-full pulls ~3000 .deb files; the apt
# retry/timeout config written at the top of this file keeps flaky mirrors from
# failing the build.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        pandoc \
        tidy \
        qpdf \
        poppler-utils \
        # ImageMagick CLI (convert, identify, montage). texlive-full already pulls
        # it in as a dependency; listed explicitly because tools rely on it
        # directly (e.g. the PAV repo's check_ticks.py, which has no fallback), so
        # it must not depend on texlive-full's dependency list (#34).
        imagemagick \
        # OCR for scanned PDFs/forms: tesseract plus German language data (English
        # comes with tesseract-ocr itself). Render pages with pdftoppm first (#34).
        tesseract-ocr \
        tesseract-ocr-deu \
        # file: identifies a file's type from its content (e.g. mail attachments).
        file \
        lmodern \
        texlive-full \
    && rm -rf /var/lib/apt/lists/*

# quarto: Posit's scientific/technical publishing system.
# The .deb asset is version-stamped (no stable "latest" name), so we resolve the
# current tag from the releases/latest redirect (github.com, not the rate-limited
# API). Arch is derived so the image builds on amd64 + arm64. Installed as a local
# .deb via `apt-get install` (not `dpkg -i`) so deps resolve; floats with @latest.
RUN arch="$(dpkg --print-architecture)" \
    && tag="$(curl --retry 3 -fsSLI -o /dev/null -w '%{url_effective}' \
        https://github.com/quarto-dev/quarto-cli/releases/latest | sed 's#.*/tag/##')" \
    && ver="${tag#v}" \
    && curl --retry 3 -fsSL -o /tmp/quarto.deb \
        "https://github.com/quarto-dev/quarto-cli/releases/download/${tag}/quarto-${ver}-linux-${arch}.deb" \
    && apt-get update \
    && apt-get install -y --no-install-recommends /tmp/quarto.deb \
    && rm /tmp/quarto.deb \
    && rm -rf /var/lib/apt/lists/* \
    && quarto --version

# typst: modern markup-based typesetting system (Rust binary). Quarto bundles its
# own typst, but only reachable as `quarto typst`; this puts a standalone `typst`
# on PATH. Not in Ubuntu noble apt, so we fetch the static musl build from the
# releases/latest download (floats with @latest). Asset names use Rust target
# triples, so map dpkg's amd64/arm64 to x86_64/aarch64 for the multi-arch build.
# The tarball holds a single `typst-<triple>/` dir; --strip-components=1 drops it
# and we extract only the binary into /usr/local/bin (needs xz-utils, above).
RUN case "$(dpkg --print-architecture)" in \
        amd64) triple=x86_64-unknown-linux-musl ;; \
        arm64) triple=aarch64-unknown-linux-musl ;; \
        *) echo "unsupported arch for typst" >&2; exit 1 ;; \
    esac \
    && curl --retry 3 -fsSL \
        "https://github.com/typst/typst/releases/latest/download/typst-${triple}.tar.xz" \
        | tar -xJ -C /usr/local/bin --strip-components=1 "typst-${triple}/typst" \
    && typst --version

# CRAN apt repo + R. Provides current R instead of Ubuntu's stock r-base.
# libopenblas0-pthread: multi-threaded OpenBLAS. Installing it registers it via
# update-alternatives as libblas.so.3 / liblapack.so.3 with higher priority than
# the reference BLAS, so R uses it automatically (several times faster matrix
# products, e.g. neural-network demos in base R). The image defaults to ONE BLAS
# thread (ENV OPENBLAS_NUM_THREADS=1 near the end, see there for why and how to
# opt back in to multi-threading).
# The key is scoped via [signed-by=...] so it authenticates ONLY the CRAN repo
# (modern apt practice, matching the charm.sh block below), rather than dropping
# it into trusted.gpg.d where it would be trusted for every repo system-wide.
RUN install -d -m 0755 /etc/apt/keyrings \
    && curl --retry 3 -fsSL https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc \
        -o /etc/apt/keyrings/cran_ubuntu_key.asc \
    && echo "deb [signed-by=/etc/apt/keyrings/cran_ubuntu_key.asc] https://cloud.r-project.org/bin/linux/ubuntu noble-cran40/" \
        > /etc/apt/sources.list.d/cran.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        r-base \
        r-base-dev \
        libopenblas0-pthread \
    && rm -rf /var/lib/apt/lists/*

# R packages via pak (tidyverse + mlr3 ecosystem). See install_packages.R for
# the package list, PPM date pin, and repository policy.
# SLDS_PPM_DATE: the PPM snapshot date (YYYY-MM-DD). CI passes the calendar-rule
# date (Sunday of the current week minus 7 days); empty = install_packages.R
# applies the same rule itself, so a plain `docker build` works. Declared right
# here, not at the top: a changed value invalidates the cache from its first use
# on, so the weekly date change rebuilds R and everything below, but not the
# system layers above. Also stamped as ENV + label at the end (provenance).
ARG SLDS_PPM_DATE=
COPY install_packages.R /tmp/install_packages.R
RUN Rscript /tmp/install_packages.R && rm /tmp/install_packages.R

# Python tooling. We deliberately do NOT install a global stack,
# projects are supposed to handle this locally. The only libraries installed
# for the system interpreter are httpx and smbprotocol (see their block below).
# Ubuntu's PEP 668 EXTERNALLY-MANAGED marker is left in place, so any other
# global install is still refused unless it passes --break-system-packages.
#
# copier (project/template scaffolding CLI) is a *tool*, not a library, so it
# goes in as an isolated `uv` tool: its own venv under /opt/uv/tools with the
# launcher symlinked into /usr/local/bin, so the runtime `yolo` user finds
# `copier` on PATH (the build runs as root). The env vars are scoped to this RUN
# so a `yolo`-user `uv tool install` at runtime still uses its own ~/.local dirs.
RUN UV_TOOL_DIR=/opt/uv/tools UV_TOOL_BIN_DIR=/usr/local/bin \
        uv tool install --no-cache copier \
    && copier --version

# ansible-core: Ansible controller, so `make deploy` in the wintermute-vms
# repos runs straight from the box without their install-prerequisites.sh venv.
# Same isolated-uv-tool pattern as copier above; version floats (unpinned).
# The collections those playbooks use (ansible.posix, community.general,
# community.docker) are baked into /usr/share/ansible/collections — part of
# Ansible's default collections search path, so every user sees them.
# They come from their newest GitHub releases, not from galaxy.ansible.com: a
# long outage of Galaxy failed the weekly build (#39). The PyPI package
# `ansible` is not the alternative: it brings about 90 collections (259 MB).
# community.library_inventory_filtering is a dependency of community.docker. If
# a collection gains another dependency, ansible-galaxy asks Galaxy for it; add
# its repo to the list then. The sources and ansible-galaxy's scratch dir under
# /root/.ansible are removed afterwards.
RUN UV_TOOL_DIR=/opt/uv/tools UV_TOOL_BIN_DIR=/usr/local/bin \
        uv tool install --no-cache ansible-core \
    && src="$(mktemp -d)" \
    && for repo in ansible.posix community.general community.docker \
                   community.library_inventory_filtering; do \
           url="https://github.com/ansible-collections/${repo}" \
           && tag="$(curl --retry 3 -fsSLI -o /dev/null -w '%{url_effective}' "${url}/releases/latest")" \
           && mkdir "${src}/${repo}" \
           && curl --retry 3 -fsSL "${url}/archive/refs/tags/${tag##*/}.tar.gz" \
                | tar -xz -C "${src}/${repo}" --strip-components=1 \
           || exit 1; \
       done \
    && ansible-galaxy collection install -p /usr/share/ansible/collections "${src}"/* \
    && rm -rf "${src}" /root/.ansible \
    && ansible-playbook --version

# ruff: Python linter (Rust binary, shipped as a PyPI wheel). `make verify` in
# the wintermute-vms repos runs `ruff check` (cpu/ and gpu/ scripts/verify.sh);
# without it on PATH, verify fails in any checkout that lacks the host-built
# `.tools` venv (worktree, fresh clone, PR checkout) (#33).
# Same isolated-uv-tool pattern as copier/ansible-core above; version floats.
# That is safe for verify: it selects only stable rule groups explicitly
# (E4,E7,E9,F,I), so the result does not depend on ruff's default rule set.
RUN UV_TOOL_DIR=/opt/uv/tools UV_TOOL_BIN_DIR=/usr/local/bin \
        uv tool install --no-cache ruff \
    && ruff --version

# openstack: OpenStack command line client. In slds-lmu/wintermute-gpu, `make
# keypair` uploads the SSH key with it, and the runbooks inspect the VM with it.
# That repo installs no tools of its own (slds-lmu/wintermute-gpu#11).
# Same isolated-uv-tool pattern as copier/ansible-core above; version floats.
RUN UV_TOOL_DIR=/opt/uv/tools UV_TOOL_BIN_DIR=/usr/local/bin \
        uv tool install --no-cache python-openstackclient \
    && openstack --version

# httpx, smbprotocol: Python libraries that scripts of slds-lmu/wintermute-gpu
# import: httpx in scripts/test-brain.py (part of `make deploy-app`), smbprotocol
# (module smbclient) in scripts/check-smb.py (part of `make secrets`).
# Exception to the isolated-uv-tool pattern: they are libraries without a command,
# and the scripts run with the system python3. smbprotocol has no Ubuntu 24.04
# package, so both come from PyPI. They go to /usr/local/lib/python3.12/dist-packages,
# next to and not over the apt packages in /usr/lib/python3. --break-system-packages
# is needed because Ubuntu marks its Python as externally managed. Versions float.
RUN uv pip install --system --python /usr/bin/python3 --break-system-packages --no-cache \
        httpx smbprotocol \
    && /usr/bin/python3 -c 'import httpx, smbclient'

# mkdocs + Material for MkDocs: static-site generator used by the chair intranet
# (slds-lmu/wintermute-intranet), so `mkdocs build --strict` and a rendered-page
# check can run in the box before a push instead of only in CI. (Giving the box
# the Docker socket to run the intranet's builder image is deliberately not the
# alternative: that amounts to root on the host.)
# Same isolated-uv-tool pattern as copier/ansible-core above. pymdown-extensions
# comes in as a dependency of mkdocs-material.
# DELIBERATE PIN (exception to the float-everything rule for non-R tools):
# mkdocs-material is pinned to the version of the intranet's production builder
# image (FROM squidfunk/mkdocs-material:<ver> in wintermute-intranet's
# builder/Dockerfile), so local builds match CI. When the intranet bumps its
# builder, bump this ARG too. Only Material is pinned; mkdocs and its other deps
# resolve freely within Material's constraints.
ARG MKDOCS_MATERIAL_VERSION=9.8.0
RUN UV_TOOL_DIR=/opt/uv/tools UV_TOOL_BIN_DIR=/usr/local/bin \
        uv tool install --no-cache mkdocs \
        --with "mkdocs-material==${MKDOCS_MATERIAL_VERSION}" \
    && mkdocs --version \
    # Print the installed Material version from the tool venv to confirm the pin.
    && /opt/uv/tools/mkdocs/bin/python -c \
        "from importlib.metadata import version; print('mkdocs-material', version('mkdocs-material'))"

# air: Posit's R formatter (Rust binary). The cargo-dist installer drops the
# binary at /root/.local/bin/air; move it to /usr/local/bin so every user
# finds it on PATH, then strip the rc-file edits the installer leaves behind.
# The `|| true` is grouped with the sed ONLY (some rc files may not exist):
# ungrouped, it covered the whole && chain and swallowed a failed install (#15).
# `air --version` then proves the binary is really there and runs.
RUN curl --retry 3 -LsSf https://github.com/posit-dev/air/releases/latest/download/air-installer.sh | sh \
    && mv /root/.local/bin/air /usr/local/bin/air \
    && rm -rf /root/.local /root/.config/air \
    && { sed -i '/\.local\/bin\/env/d' /root/.zshrc /root/.bashrc /root/.profile 2>/dev/null || true; } \
    && air --version

# jarl: "just another R linter" (Rust binary). Same cargo-dist installer as air
# above, so we mirror that block: install, move onto PATH, strip its rc-edits
# (`|| true` grouped with the sed only), and remove only jarl's own receipt dir
# under /root/.config, not the whole directory.
RUN curl --retry 3 --proto '=https' --tlsv1.2 -LsSf \
        https://github.com/etiennebacher/jarl/releases/latest/download/jarl-installer.sh | sh \
    && mv /root/.local/bin/jarl /usr/local/bin/jarl \
    && rm -rf /root/.local /root/.config/jarl \
    && { sed -i '/\.local\/bin\/env/d' /root/.zshrc /root/.bashrc /root/.profile 2>/dev/null || true; } \
    && jarl --version

# Claude Code is INHERITED from the base finbarr/yolobox image as-is — no
# reinstall, launch shim, host<->box bridge, version check, or updater pinning.
# The self-updater is left ENABLED, so the in-box `claude` floats on the
# persistent /home/yolo volume and may drift from the image's version (accepted;
# add `ENV DISABLE_AUTOUPDATER=1` to pin). Isolation is host-side via the yolobox
# config.toml `claude_config` flag, not here. See README "Claude Code".

# Interactive shell setup: zsh + plugins + starship prompt.
# The upstream yolobox base ships fzf but its
# shell-integration scripts under /usr/share/doc/fzf/examples/ are stripped by
# Ubuntu's dpkg.cfg.d/excludes (path-exclude=/usr/share/doc/*). We add a
# path-include for that directory BEFORE reinstalling fzf so the key-bindings
# and completion files get unpacked. Then install zsh and the two plugins.
RUN echo 'path-include=/usr/share/doc/fzf/examples/*' \
        > /etc/dpkg/dpkg.cfg.d/zz-keep-fzf-shell-integration \
    && apt-get update \
    && apt-get install -y --no-install-recommends --reinstall fzf \
    && apt-get install -y --no-install-recommends \
        zsh \
        zsh-autosuggestions \
        zsh-syntax-highlighting \
    && rm -rf /var/lib/apt/lists/*

# starship: cross-shell prompt (Rust binary). Its config is composed in the
# shell-setup block below.
RUN curl --retry 3 -fsSL https://starship.rs/install.sh \
        | sh -s -- --yes --bin-dir /usr/local/bin \
    && starship --version

# yq: YAML/JSON/XML processor (mikefarah/yq, Go binary). Not in Ubuntu apt,
# so we fetch the latest release directly into /usr/local/bin. The arch is
# derived so the image builds correctly on both linux/amd64 and linux/arm64:
# `dpkg --print-architecture` returns amd64 / arm64, which match yq's release
# asset suffixes verbatim (yq_linux_amd64 / yq_linux_arm64).
RUN arch="$(dpkg --print-architecture)" \
    && curl --retry 3 -fsSL -o /usr/local/bin/yq \
        "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_${arch}" \
    && chmod +x /usr/local/bin/yq \
    && yq --version

# gitleaks: secret scanner for git repos / files (Go binary). Not in Ubuntu noble
# apt. Like quarto, the asset name is version-stamped, so resolve the current tag
# from the releases/latest redirect (not the rate-limited API); floats with
# @latest. Assets use x64/arm64, so map dpkg's amd64 -> x64 for the multi-arch
# build. The tarball also holds LICENSE/README; extract only the binary.
RUN case "$(dpkg --print-architecture)" in \
        amd64) arch=x64 ;; \
        arm64) arch=arm64 ;; \
        *) echo "unsupported arch for gitleaks" >&2; exit 1 ;; \
    esac \
    && tag="$(curl --retry 3 -fsSLI -o /dev/null -w '%{url_effective}' \
        https://github.com/gitleaks/gitleaks/releases/latest | sed 's#.*/tag/##')" \
    && ver="${tag#v}" \
    && curl --retry 3 -fsSL \
        "https://github.com/gitleaks/gitleaks/releases/download/${tag}/gitleaks_${ver}_linux_${arch}.tar.gz" \
        | tar -xz -C /usr/local/bin gitleaks \
    && gitleaks version

# gh-dash: terminal dashboard for GitHub PRs and issues (Go binary, static), to
# keep an overview of what Claude opened or changed. Recommended by the wiki page
# on Claude Code + GitHub (slds-lmu/wintermute#74).
# NOT installed the upstream way (`gh extension install dlvhdr/gh-dash`): that
# lands in ~/.local/share/gh/extensions, i.e. on the persistent /home/yolo volume,
# which shadows anything baked there and so never reaches existing boxes. Instead
# the standalone release binary goes into /usr/local/bin. Consequence: run it as
# `gh-dash`, not `gh dash` — gh only discovers extensions in its own data dir,
# never on PATH (and has no system-wide alias config). Users who want `gh dash`
# can add a per-user alias once: gh alias set --shell dash 'gh-dash "$@"'.
# Asset names are version-stamped (gh-dash_<tag>_linux-<arch>), so the tag is
# resolved from the releases/latest redirect (not the rate-limited API), like
# gitleaks above; floats with @latest. dpkg's amd64/arm64 match the asset
# suffixes verbatim, as for yq.
RUN arch="$(dpkg --print-architecture)" \
    && tag="$(curl --retry 3 -fsSLI -o /dev/null -w '%{url_effective}' \
        https://github.com/dlvhdr/gh-dash/releases/latest | sed 's#.*/tag/##')" \
    && curl --retry 3 -fsSL -o /usr/local/bin/gh-dash \
        "https://github.com/dlvhdr/gh-dash/releases/download/${tag}/gh-dash_${tag}_linux-${arch}" \
    && chmod +x /usr/local/bin/gh-dash \
    && gh-dash --version

# tofu (OpenTofu): infrastructure-as-code CLI (Go binary). `make verify` in
# wintermute-vms gpu/ runs `tofu fmt`, `init -backend=false` and `validate`
# (gpu/scripts/verify.sh) (#33). `init` downloads the providers at run time, so
# that step needs network in the box.
# DELIBERATE PIN (exception to the float-everything rule for non-R tools, like
# MKDOCS_MATERIAL_VERSION above): TOFU_VERSION matches `TOFU_VERSION` in
# wintermute-vms .github/workflows/ci.yml, so `make verify` in the box checks
# with the same OpenTofu as CI. When wintermute-vms bumps it, bump this ARG too.
# Because the version is pinned, the tarball is verified against the release's
# SHA256SUMS file (sha256sum -c fails the build on a mismatch, and also when the
# sums file has no line for the asset). dpkg's amd64/arm64 match the asset
# suffixes verbatim. The tarball also holds CHANGELOG/LICENSE/README; extract
# only the binary into /usr/local/bin. --no-same-owner: as root, tar would
# otherwise keep the release builder's uid/gid on the file.
ARG TOFU_VERSION=1.12.3
RUN arch="$(dpkg --print-architecture)" \
    && asset="tofu_${TOFU_VERSION}_linux_${arch}.tar.gz" \
    && base="https://github.com/opentofu/opentofu/releases/download/v${TOFU_VERSION}" \
    && tmp="$(mktemp -d)" \
    && curl --retry 3 -fsSL -o "${tmp}/${asset}" "${base}/${asset}" \
    && curl --retry 3 -fsSL -o "${tmp}/SHA256SUMS" "${base}/tofu_${TOFU_VERSION}_SHA256SUMS" \
    # Keep only the asset's line (exact name, end-anchored) and check it.
    && (cd "${tmp}" && grep " ${asset}\$" SHA256SUMS | sha256sum -c -) \
    && tar -xzf "${tmp}/${asset}" --no-same-owner -C /usr/local/bin tofu \
    && rm -rf "${tmp}" \
    && tofu version

# glow: Charm.sh terminal Markdown renderer. Not in Ubuntu 24.04 noble repos
# (lands in 25.04+), so we use Charm's official apt repo. The key is scoped
# via [signed-by=...] so it only authenticates packages from repo.charm.sh
# (modern apt practice; doesn't globally trust the Charm key for other repos).
RUN install -d -m 0755 /etc/apt/keyrings \
    && curl --retry 3 -fsSL https://repo.charm.sh/apt/gpg.key \
        | gpg --dearmor -o /etc/apt/keyrings/charm.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/charm.gpg] https://repo.charm.sh/apt/ * *" \
        > /etc/apt/sources.list.d/charm.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends glow \
    && rm -rf /var/lib/apt/lists/*

# npm global CLIs: the install prefix MUST be overridden to /usr/local.
# The base image sets npm's global prefix to /home/yolo/.npm-global, so a plain
# `npm install -g` here would put the CLI under $HOME, which the persistent
# /home/yolo volume hides at runtime. The tool then works during the build
# (`--version` passes) but is missing in every box. NPM_CONFIG_PREFIX is set
# for these RUN commands only (not as an ENV), so at runtime `npm -g` as `yolo`
# still goes to the user-writable ~/.npm-global. Result: the CLIs' modules land in
# /usr/local/lib/node_modules and their launchers in /usr/local/bin.
# image-check.sh asserts both CLIs resolve on PATH outside $HOME.

# cspell: source-code-aware spell checker (npm global CLI; node/npm from base).
RUN NPM_CONFIG_PREFIX=/usr/local npm install -g cspell \
    && cspell --version

# defuddle: extracts the main content of a web page (article text, metadata) as
# clean HTML/Markdown; ships a `defuddle` CLI (e.g. `defuddle parse <url> --md`).
# npm global CLI like cspell (same /usr/local prefix, see above); the former
# separate `defuddle-cli` package is deprecated and merged into `defuddle`.
# Floats with @latest.
RUN NPM_CONFIG_PREFIX=/usr/local npm install -g defuddle \
    && defuddle --version

# System-wide git config for every user (root + yolo): delta pager wiring plus a
# couple of behavior tweaks (init.defaultBranch, pull.rebase, merge.conflictStyle).
# Shipped as a standalone file (like the zsh dotfiles) instead of a stack of
# `git config --system` commands. See yolobox/gitconfig for the documented
# contents. Users can still override anything in their own ~/.gitconfig.
COPY gitconfig /etc/gitconfig

# Ship the interactive shell + prompt config SYSTEM-WIDE (under /etc), NOT into
# /home/yolo. At runtime yolobox bind-mounts a persistent home volume over
# /home/yolo, which shadows any dotfile baked into the image's home — so a baked
# ~/.zshrc / ~/.zsh_aliases / ~/.config/starship.toml would silently never load.
# Installing under /etc keeps them effective regardless of the volume:
#   /etc/zsh/zshrc.d/10-slds.zsh — interactive behavior, plugin wiring, prompt
#   /etc/zsh/zsh_aliases         — ls/grep colors, R alias
#   /etc/starship.toml           — composed prompt config (see STARSHIP_CONFIG)
# These are root-owned system files; a user wanting to customize drops their own
# ~/.zsh_aliases in the home volume (still sourced by our zshrc as an override).
COPY zshrc        /etc/zsh/zshrc.d/10-slds.zsh
COPY zsh_aliases  /etc/zsh/zsh_aliases
COPY starship-extra.toml /tmp/starship-extra.toml
# The stock /etc/zsh/zshrc does not read any drop-in dir, so append a tiny
# loader that sources /etc/zsh/zshrc.d/*.zsh for every interactive shell. We
# append (not overwrite) to preserve the distro keybindings/compinit; (N) is the
# null-glob qualifier so an empty dir is not an error.
RUN printf '\n# ---- slds drop-ins (added by the slds-yolobox image) ----\nfor _f in /etc/zsh/zshrc.d/*.zsh(N); do source "$_f"; done\nunset _f\n' >> /etc/zsh/zshrc \
    # Suppress zsh's built-in new-user wizard (`zsh-newuser-install`). zsh fires
    # it for any interactive shell whose user has NONE of ~/.zshenv ~/.zprofile
    # ~/.zshrc ~/.zlogin. yolobox mounts an EMPTY persistent volume over
    # /home/yolo at runtime, shadowing any dotfile we bake into the image, so on
    # first launch zsh sees a "new user" and prompts the wizard. No config edit
    # disables it — zsh requires an actual startup file in $HOME — so seed an
    # empty ~/.zshrc live from /etc/zsh/zshenv (sourced FIRST, before the wizard
    # check). Guarded: only for interactive shells, and never clobbers a real
    # user ~/.zshrc. All real config stays system-wide in /etc/zsh; this stub is
    # just the user's personal override point (sourced after the system zshrc).
    && printf '\n# Seed an empty ~/.zshrc on first interactive start so zsh-newuser-install\n# does not prompt on the empty /home/yolo volume (see Dockerfile). Never\n# clobbers a real user file; all system config lives in /etc/zsh.\n[[ -o interactive && ! -e ${ZDOTDIR:-$HOME}/.zshrc ]] && : > ${ZDOTDIR:-$HOME}/.zshrc 2>/dev/null\n' >> /etc/zsh/zshenv \
    # Compose the starship prompt config: the plain-text-symbols preset (no Nerd
    # Font required) deep-merged with starship-extra.toml (our format /
    # directory / cmd_duration overrides). We must MERGE, not `cat`: both files
    # define a `[directory]` table (the preset sets `read_only`, our extra sets
    # truncation), and two `[directory]` headers in one file is a TOML
    # `duplicate key` error that makes starship reject the WHOLE config and fall
    # back to its default prompt. `yq` (installed above) deep-merges the tables
    # so colliding sections fold into one. Written to /etc so the home-volume
    # mount can't shadow it; surfaced to starship via ENV STARSHIP_CONFIG below.
    && starship preset plain-text-symbols -o /tmp/starship-base.toml \
    && yq eval-all -p toml -o toml 'select(fileIndex==0) * select(fileIndex==1)' \
        /tmp/starship-base.toml /tmp/starship-extra.toml > /etc/starship.toml \
    && rm /tmp/starship-base.toml /tmp/starship-extra.toml \
    # Make zsh the login shell for `yolo` (edits /etc/passwd, outside the home
    # volume, so it survives). Note: GNU parallel's first-run citation nag is
    # per-user state under $HOME/.parallel (no system-wide path), so it cannot be
    # silenced image-wide here — it is left to first-run / the user.
    && chsh -s /bin/zsh yolo \
    # Hand interactive bash off to zsh. `yolobox shell` launches bash directly,
    # bypassing the zsh login shell set above (yolobox has no shell-selection
    # flag), so without this an interactive bash gets none of our aliases /
    # functions / prompt / plugins (all zsh-only under /etc/zsh). Appended to
    # /etc/bash.bashrc, which BOTH interactive login bash (via /etc/profile) and
    # interactive non-login bash source. The `case $- in *i*)` guard fires ONLY
    # for interactive shells — non-interactive `bash -c` (the agent's tool calls,
    # scripts) does not read this file at all and is untouched.
    # `exec` replaces the process so there's no lingering bash. Escape hatch:
    # `NO_ZSH=1 bash` (or any non-interactive bash) stays in bash.
    && printf '%s\n' \
        '' \
        '# Hand interactive bash off to zsh (the configured shell); see Dockerfile.' \
        'case $- in' \
        '  *i*)' \
        '    if [ -z "$ZSH_VERSION" ] && [ -z "$NO_ZSH" ] && [ -x /usr/bin/zsh ]; then' \
        '      export SHELL=/usr/bin/zsh' \
        '      exec /usr/bin/zsh -l' \
        '    fi' \
        '    ;;' \
        'esac' \
        >> /etc/bash.bashrc

# SHELL=/bin/zsh exposes the chosen interactive shell to subprocesses (tmux,
# git, sub-shells) so they pick zsh as well.
# LC_NUMERIC=C keeps R / packaging / scripts using `.` as decimal separator
# regardless of LANG. Set at the Docker layer so even non-interactive shells
# (Rscript invoked from cron, scripts launched via `zsh -c`) inherit it; the
# .zshrc also exports it as a belt-and-braces for shells that bypass ENV.
# STARSHIP_CONFIG points starship at the system-wide /etc/starship.toml composed
# above, so the prompt config survives the home-volume mount over /home/yolo.
# OPENBLAS_NUM_THREADS=1 (issue #8): by default OpenBLAS uses one thread per
# visible core in EVERY R process. With process-level parallelism (mlr3 + future,
# mclapply, foreach) N workers x all-cores threads oversubscribe the CPU and can
# run slower than the reference BLAS. One thread keeps parallel workloads
# predictable; single-process matrix-heavy code opts back in with e.g.
# `OPENBLAS_NUM_THREADS=8 Rscript ...` (must be set before R starts: OpenBLAS
# reads it at load time, before ~/.Renviron) or, inside a running session,
# RhpcBLASctl::blas_set_num_threads() (installed via install_packages.R).
# Set here, in this late cheap layer, so changing it doesn't bust the R cache.
ENV SHELL=/bin/zsh \
    LC_NUMERIC=C \
    OPENBLAS_NUM_THREADS=1 \
    STARSHIP_CONFIG=/etc/starship.toml

# ── Image build metadata ─────────────────────────────────────────────────────
# Stamp build provenance into the image so the version numbers worth comparing
# are actually recoverable later: WHICH commit this SLDS image was built from,
# WHEN, and WHICH upstream finbarr/yolobox base it was layered on. Without this
# the base digest is unknowable after the fact (the `FROM` tag floats and the
# built image records nothing about what `:latest` resolved to). Inside a box
# they are plain environment variables (`env | grep SLDS_`); on the host,
# yolobox-doctor.sh reads the same ENV from the image config via `docker image
# inspect`. CI fills the args in (see .github/workflows/docker-yolobox.yml);
# all default to "unknown" so a plain `docker build yolobox` — no buildx, no CI —
# still succeeds.
#   SLDS_IMAGE_REVISION — git commit this image was built from (the SLDS version)
#   SLDS_IMAGE_CREATED  — RFC3339 build timestamp
#   SLDS_BASE_IMAGE     — upstream base ref (must match the FROM line at top)
#   SLDS_BASE_DIGEST    — that base's immutable digest, resolved at build time
#   SLDS_PPM_DATE       — R package snapshot date (ARG declared at the R block;
#                         "unknown" if a local build let the R script pick it)
# Commit + PPM date together reproduce the R package set exactly.
# Declared LAST on purpose: these args change on every build, so keeping them
# below all the heavy RUN layers means a metadata-only change rebuilds just this
# tiny ENV/LABEL layer instead of busting the whole cache.
ARG SLDS_IMAGE_REVISION=unknown
ARG SLDS_IMAGE_CREATED=unknown
ARG SLDS_BASE_IMAGE=ghcr.io/finbarr/yolobox:latest
ARG SLDS_BASE_DIGEST=unknown
# ENV: readable from both sides. A running container cannot inspect its OWN
# image's labels without the container runtime (which the box does not get), but
# ENV baked here is always present in the container's environment, so a user in
# a box can read it directly. On the host, yolobox-doctor.sh reads these same
# ENV entries from the image config (`docker image inspect` .Config.Env).
ENV SLDS_IMAGE_REVISION=${SLDS_IMAGE_REVISION} \
    SLDS_IMAGE_CREATED=${SLDS_IMAGE_CREATED} \
    SLDS_BASE_IMAGE=${SLDS_BASE_IMAGE} \
    SLDS_BASE_DIGEST=${SLDS_BASE_DIGEST} \
    SLDS_PPM_DATE=${SLDS_PPM_DATE:-unknown}
# LABELs: standard OCI keys surfaced by `docker image inspect`, for registries
# and other tooling that look for them. org.opencontainers.image.base.{name,digest}
# are the OCI-blessed way to record the upstream base an image derives from.
# (There is no OCI key for the PPM date, so it is recorded as ENV only.)
LABEL org.opencontainers.image.title="slds-yolobox" \
      org.opencontainers.image.source="https://github.com/slds-lmu/wintermute-docker" \
      org.opencontainers.image.revision="${SLDS_IMAGE_REVISION}" \
      org.opencontainers.image.created="${SLDS_IMAGE_CREATED}" \
      org.opencontainers.image.base.name="${SLDS_BASE_IMAGE}" \
      org.opencontainers.image.base.digest="${SLDS_BASE_DIGEST}"

# Restore the unprivileged default user from the upstream image so containers
# launched from this image keep dropping privileges by default.
USER yolo
WORKDIR /home/yolo

# Final image check (issue #17): assert the in-image contract AS the default
# user, after every other layer — user is yolo, core tools on PATH,
# OPENBLAS_NUM_THREADS / LC_NUMERIC set, R still on OpenBLAS. A failure fails the
# build, so CI (both arches, PRs too) and local builds catch a broken image before
# it is pushed. See yolobox/image-check.sh. The script stays in the image so it
# can be re-run inside a box. Plain COPY (root-owned, no --chmod) + `sh` keeps
# this working with the legacy builder, without buildx.
COPY image-check.sh /usr/local/share/slds-yolobox/image-check.sh
RUN sh /usr/local/share/slds-yolobox/image-check.sh

# Reset the build shell to Docker's default (set to bash + pipefail at the top,
# #15). SHELL is stored in the image config and inherited by derived images, so
# without this reset every downstream .yolobox.Dockerfile fragment would silently
# run under bash -o pipefail instead of Docker's default /bin/sh.
SHELL ["/bin/sh", "-c"]
