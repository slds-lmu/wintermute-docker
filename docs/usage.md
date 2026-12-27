# Using the image

How-tos for working in a box with the `slds-yolobox` image. First steps: `README.md`.

## Extra software for one project

You do not need a new image for a few extra tools. yolobox reads `.yolobox.toml` in the
project and builds a derived image from it, which it caches:

```toml
# .yolobox.toml
[customize]
packages = ["default-jdk"]            # extra apt packages
dockerfile = ".yolobox.Dockerfile"    # for everything that apt cannot do
```

yolobox pastes the content of `.yolobox.Dockerfile` after its own `FROM` line and the
apt packages, and builds with the project directory as context. So:

- **Switch to `root` for system-wide installs.** The fragment runs as `yolo`, who cannot
  write to the R library, Python's packages or `/usr/local/bin`. Always end with
  `USER yolo`, otherwise every box of the project runs as `root`.
- **Install nothing into `$HOME`.** The volume mounted at `/home/yolo` hides it in the box.

More: <https://yolobox.dev/customizing>.

### R packages

```dockerfile
# .yolobox.Dockerfile
USER root
RUN Rscript -e 'options(repos = c(PPM = "https://packagemanager.posit.co/cran/__linux__/noble/<DATE>")); pak::pak(c("pkgA", "pkgB"))'
USER yolo
```

Replace `<DATE>` by a fixed date such as `2026-06-21`; with `latest`, versions change at
every rebuild. The date of the image's own packages is in `SLDS_PPM_DATE`
(`env | grep SLDS_` in a box). A package without a binary is compiled; the usual
headers are in the image.

### Python packages

The image has no global Python stack. Use a `uv` environment in the project, or install
into the derived image:

```dockerfile
# .yolobox.Dockerfile
USER root
RUN uv pip install --system --break-system-packages --exclude-newer <DATE> <packages>
USER yolo
```

`--break-system-packages` is needed because Ubuntu protects its Python against global
installs. It is safe here: the packages go to `/usr/local/lib/python3.12/dist-packages`,
which apt never writes to. They take precedence over an apt package of the same name.

To leave the system Python alone, create an environment outside `$HOME`:
`uv venv /opt/venv`, `uv pip install --python /opt/venv/bin/python …`, and
`ENV PATH=/opt/venv/bin:$PATH`.

For another Python version: `uv venv --python <version>`.

## R: BLAS threads and stable numbers

R uses OpenBLAS with one thread, so parallel workers do not compete for the cores. For a
single process with large matrices, allow more:

- before R starts: `OPENBLAS_NUM_THREADS=8 Rscript script.R`
- in a running session: `RhpcBLASctl::blas_set_num_threads(8)`

`~/.Renviron` and `Sys.setenv()` have no effect, because OpenBLAS reads the variable
before R reads them.

Results of matrix operations (`%*%`, `solve`, `lm`, …) can differ in the last digits from
another BLAS, another CPU, another number of threads, and images from before December 2026.
This matters if you compare regenerated figures or printed numbers with a committed version.

- In tests, compare with a tolerance (`all.equal()`, `testthat::expect_equal()`), not with
  `identical()`.
- For the same numbers in every run on one machine, keep the number of threads fixed.
- For the numbers of the reference BLAS, switch to it. This lasts until the box is
  relaunched and affects R sessions started afterwards:

  ```sh
  a="$(uname -m)-linux-gnu"
  sudo update-alternatives --set "libblas.so.3-$a"   "/usr/lib/$a/blas/libblas.so.3"
  sudo update-alternatives --set "liblapack.so.3-$a" "/usr/lib/$a/lapack/liblapack.so.3"
  # back to OpenBLAS:
  sudo update-alternatives --auto "libblas.so.3-$a"
  sudo update-alternatives --auto "liblapack.so.3-$a"
  ```

`sessionInfo()` shows which BLAS a session uses.

## What survives a restart

yolobox mounts one persistent volume at `/home/yolo`. Shell history, your own dotfiles
and the zoxide database survive restarts and new images. Everything outside `/home/yolo`
and the project is reset at every launch.

### Claude Code

Two settings of yolobox's `config.toml` decide what Claude Code finds in the box:

- `claude_config = false`: nothing comes from the host. Claude's state in the box is its
  own, and you log in there.
- `claude_config = true` (yolobox's default): `~/.claude` of the host is copied into the
  box at every start. Changes in the box do not go back.

For runs without a login (`claude -p`), pass a token from `claude setup-token` as
`CLAUDE_CODE_OAUTH_TOKEN`. A new `/login` in one box can log out another.

Claude Code updates itself in the box and stores the new version under `/home/yolo`, so
it can be newer than the one in the image. To keep the image's version, set
`DISABLE_AUTOUPDATER=1`.

## Several boxes at once

Boxes on different projects do not disturb each other, with one exception: they share the
volume at `/home/yolo`, and with it shell history and Claude's files. `--scratch` gives a
box a temporary home instead.

Two boxes on the same project also share the working tree, and two agents can overwrite
each other's changes. Use a git worktree or yolobox's fork mode if both edit.

## Pinning an image

Set `image` in `config.toml` to a digest,
`ghcr.io/slds-lmu/slds-yolobox@sha256:<digest>`, which `docker image inspect` or
`scripts/yolobox-doctor.sh` shows. A dated tag such as `:2026-12-20` is easier to read,
but moves if the image is built again on the same day.

## gh-dash

Run it as `gh-dash`. For `gh dash`, define an alias once:
`gh alias set --shell dash 'gh-dash "$@"'`.
