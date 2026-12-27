# wintermute-docker

This repository builds `slds-yolobox`, the container image in which members of the SLDS
chair at LMU Munich run Claude Code and other AI coding agents. By default, an agent in a
box sees only the project it works on, not the rest of your computer.

The image extends [yolobox](https://github.com/finbarr/yolobox) with the tools for our
lectures, papers and R packages: R with the tidyverse and mlr3, LaTeX, Quarto, Typst, and
tools for Python, C++, git and our servers. It is public and runs on amd64 and arm64:
`ghcr.io/slds-lmu/slds-yolobox`.

## Quick start

1. Install a container runtime (e.g. Docker) and [yolobox](https://yolobox.dev/).

2. Set the image in `~/.config/yolobox/config.toml`:

   ```toml
   image = "ghcr.io/slds-lmu/slds-yolobox:latest"
   ```

3. Start a box in your project:

   ```sh
   cd /path/to/project
   yolobox claude    # Claude Code
   yolobox shell     # or a shell
   ```

The image is rebuilt every Sunday and after changes. Get the newest one with

```sh
docker pull ghcr.io/slds-lmu/slds-yolobox:latest
```

[`docs/usage.md`](docs/usage.md) explains how to add packages for one project, change the
number of BLAS threads, pin an image, and run several boxes at once.

## If something does not work

Two scripts in a clone of this repository report what is wrong. Neither changes your
setup.

```sh
sh scripts/yolobox-doctor.sh    # on the host, from the root of this repository
sh scripts/yolobox-check.sh     # inside a box, from the project directory
```

A `FAIL` in the second one means that the box is not safe for an agent with
`--dangerously-skip-permissions`.

## Changing the image

Tools are in `yolobox/Dockerfile`, R packages in `yolobox/install_packages.R`. Add a new
command line tool also to the list in `yolobox/image-check.sh`.

Check before you commit (the tools are in the image):

```sh
cspell lint --no-progress                      # add correct words to .cspell/project-words.txt
shellcheck -S warning scripts/*.sh yolobox/*.sh
air format . && jarl check .                   # after changes to R code
```

CI builds the image for every pull request that changes `yolobox/`, and publishes it after
a push to `main`. To build it yourself:

```sh
docker build -t slds-yolobox yolobox
```

Add `--build-arg SLDS_PPM_DATE=YYYY-MM-DD` for the R packages of a certain date.

**If the weekly build fails**, e.g. because a server is down, `:latest` stays as it is.
Open the failed run in the Actions tab later and choose "Re-run all jobs". Do not do this
if `main` has had a newer build since: it would move `:latest` back to the older commit.
"Run workflow" is no replacement, because it uses the layer cache.

## Layout

| Path | Content |
| --- | --- |
| `yolobox/` | The image: Dockerfile, R packages, shell configuration, final check |
| `scripts/` | The two diagnostic scripts |
| `.github/` | CI: image build, lint, updates of the actions |
| `docs/usage.md` | How-tos for users of the image |
| `SPEC.md` | What the image contains, how it is built and tagged, what the scripts check |
| `DECISIONS.md` | Decisions and their reasons |
| `NOTES.md` | Other facts worth knowing |
| `CLAUDE.md` | Instructions for agents |
| `air.toml`, `cspell.json`, `.cspell/` | Settings of the R formatter and the spell checker |

## License

The files of this repository are under the [MIT License](LICENSE). The software in the
image keeps its own licenses.
