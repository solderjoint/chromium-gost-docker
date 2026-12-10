# TODO

Ideas and deferred work, roughly in order of usefulness.

- **Auto-update script** — a small `update.sh` that re-runs `fetch.sh`,
  detects a version change and rebuilds the image; optionally a systemd
  user timer or cron to check weekly.
- **Deb integrity** — `fetch.sh` currently validates the ar archive but
  doesn't verify anything against the release metadata; GitHub's API
  exposes SHA-256 digests for release assets, so pin/compare the digest
  of the downloaded `.deb` against it.
- **Backup snapshot hook** — opt-in `KEEP_SNAPSHOT=1 ./run.sh` that tars
  `userdata/` after a session ends (keep last N). Deferred deliberately:
  the profile is already persisted live; snapshots are only extra safety.
- **NVIDIA GPU** — wire nvidia-container-toolkit / `--gpus all` so hardware
  GL works on NVIDIA hosts too.
- **Wayland** — run natively on Wayland (`--ozone-platform=wayland`,
  `-v $XDG_RUNTIME_DIR/...`), for hosts without XWayland.
- **Preference preseeding** — inject a first-run `Preferences` file into
  `userdata/profile` with e.g. "continue where you left off" session
  restore, download dir pinned to the volume, homepage/GOST bookmarks.
- **Language toggle** — make UI language overridable per machine without
  rebuilding (`-e LANGUAGE=ru` already works; document/add a run.sh var).
- ** Webcam/microphone passthrough** — `--device /dev/video*` and Pulse
  source routing for video calls.
- **Printing** — CUPS socket passthrough for printing from the container.
- **USB tokens / CryptoPro CSP** — explicitly out of scope for now
  (browser-only GOST works without CSP); would need pcscd passthrough,
  CSP deb and `--device /dev/bus/usb` plumbing.
- **System-store certificates in container** — for curl/wget inside the
  container only (the browser doesn't need them); low value, revisit if
  container-side CLI tooling ever matters.
- **Distrobox alternative** — a distrobox variant of the same setup for
  hosts where managing a Dockerfile is unwanted.
- **Headless mode** — blocked by an upstream chromium-gost crash at
  GPU-process init (SIGTRAP even with `--disable-gpu`); worth retesting
  on new releases. Would unlock scripted smoke tests of GOST sites.
- **Multi-machine rollout script** — one-liner that installs Docker (if
  missing), copies this folder, runs fetch + build on a fresh Debian 12/13.
