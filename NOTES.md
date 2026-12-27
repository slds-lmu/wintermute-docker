# NOTES.md (wintermute-docker)

## Build

- (2026-12-27) Duration: the weekly build without cache takes about 25 minutes, a build that changes only layers after the R packages 5 to 10 minutes.
- (2026-12-27) `ansible-core` 2.22 and `ansible` 15 need Python 3.13. With Ubuntu 24.04 (Python 3.12) the image stays at `ansible-core` 2.21.
- (2026-12-27) `galaxy.ansible.com` has been down since 2026-12-26 (<https://forum.ansible.com/t/galaxy-ansible-com-currently-down/47041>). The image does not depend on it (#39).

## yolobox

- (2026-12-07) `yolobox --version` prints the version of Claude Code. `yolobox version` prints that of yolobox.
- (2026-12-07) yolobox does not switch users around a `.yolobox.Dockerfile`: it runs as `yolo`. Tested with a derived image on the host (#14).

## Neighboring repositories

- (2026-12-24) `wintermute-vms` was split into `wintermute-cpu` and `wintermute-gpu`. Older issues and commits here use the old name.
