# Chromium-Gost in Docker

A containerized [Chromium-Gost](https://github.com/deemru/Chromium-Gost) —
the Chromium fork with built-in GOST TLS support and the Russian trusted
root CAs (MinCifry / НУЦ) — running on the host's X11 display with sound
and keyboard layout passthrough, and a persistent profile folder.

The design goal: **the host needs nothing but Docker and a running X
session.** The browser, all its libraries, fonts and the Russian trust
anchors live inside the image; the profile lives in `userdata/` on the
host, so it is portable and backupable across machines.

## Test system

Verified working on:

| Component | Value |
|---|---|
| Host OS | Debian GNU/Linux 13 (trixie), x86_64, kernel 6.12 |
| Desktop | XFCE on X11 (Xorg `:0.0` via lightdm) |
| Input method | ibus 1.5 (`xkb:us::eng` / `xkb:ru::rus`, switch: Super+Space) |
| Audio | PipeWire 1.4 with PulseAudio-compatible socket |
| Docker | 29.10.1 (overlayfs, default seccomp) |
| Container base | `debian:bookworm-slim` |

Debian 12 hosts should behave identically: all browser dependencies are in
the container, the host only supplies Docker, X11, ibus/PulseAudio sockets
(all optional — see caveats).

## Verified behaviour

- `https://gost.cryptopro.ru/` loads with a padlock (cipher suite shown in
  the window title).
- `https://nuc.voskhod.ru/` (cert issued by *Russian Trusted Sub CA*) is
  trusted out of the box.
- Russian/English layout switching works (via ibus passthrough; the switch
  applies after the browser window regains focus — normal ibus behaviour).
- Sound plays (tested with a Rutube video): a `Chromium` sink-input appears
  in the host's PulseAudio/PipeWire mixer.
- The real Chromium sandbox is active (no `--no-sandbox`, no warning bar).
- Profile persists in `userdata/profile/` across container restarts
  (History/Cookies/Sessions verified).

## Quick start

```bash
./fetch.sh     # downloads the latest chromium-gost .deb into artifacts/
./run.sh       # builds the image on first run, then starts the browser
```

Any arguments are passed to the browser, e.g. `./run.sh --window-size=1280,900`.
Close the browser window to exit; the profile stays in `userdata/`.

To upgrade later: `rm artifacts/*.deb && ./fetch.sh && docker build -t chromium-gost .`

## Files

| File | Purpose |
|---|---|
| `fetch.sh` | Queries the GitHub API for the latest release tag, downloads the `.deb` into `artifacts/`, validates the archive |
| `Dockerfile` | `bookworm-slim` + exact dependency set + the deb + ibus GTK module + ALSA→Pulse plugin |
| `entrypoint.sh` | Matches the container user's UID to the host's, fixes ownership, sets the profile into the volume, drops privileges |
| `run.sh` | Detects X11/ibus/audio/GPU on the host, wires sockets into the container, launches |
| `userdata/` | Persistent profile (`userdata/profile`) and downloads (`userdata/downloads`) |

## Certificates — why nothing needs installing

The official [gu-st.ru instruction](https://gu-st.ru/content/Literature/rasprostranenie_sertifikatov.html)
has two steps:

1. **System store** (via `install_nuc_certs.sh`) — needed for CLI tools
   (curl, openssl) and system libraries. The browser does *not* use it.
2. **Browser store** — needed for regular browsers only.

Chromium-Gost **ships the MinCifry root and both sub-CAs built in**, so step
2 is redundant for this fork, and step 1 is redundant for a container whose
only consumer is the browser. That is why every GOST site already shows a
padlock without any of the three `.cer` files being installed anywhere.

Notes on `install_nuc_certs.sh` (reviewed): it downloads the three certs
with TLS verification disabled (`curl -k`, chicken-and-egg: the site's own
chain is signed by the very root being installed), pins the root CA SHA-256
fingerprint and aborts on mismatch (good), verifies the sub-CAs chain to
the root (good), installs only to the system store, and never touches any
browser's store despite its "success" message suggesting full setup.

## Caveats and shortcomings

- **X11 only.** No Wayland support; on Wayland hosts it must run under
  XWayland (untested).
- **`--cap-add SYS_ADMIN` is required.** Chromium's own sandbox needs to
  create namespaces; Docker's default capability set (root-in-container
  included) cannot, and the SUID helper cannot compensate. Without it the
  browser aborts at the zygote; the only no-SYS_ADMIN alternative is
  `--no-sandbox`, which shows the "unsupported flag" warning bar and leaves
  the renderer process unprotected. Passing SYS_ADMIN to the container is a
  mild isolation reduction — deliberate tradeoff, keeps the browser sandbox.
- **`xhost +local:`** authorizes *all* local users to the X server (simplest
  reliable auth for containers). Fine on a single-user desktop; not for
  multi-user hosts.
- **Headless mode is broken** in the current chromium-gost build (SIGTRAP
  during GPU-process init, with or without `--disable-gpu`). Anything that
  would use `--headless` (scripted tests, screenshots) does not work.
- **Layout switching via ibus applies after the window regains focus.**
  This is normal ibus per-window tracking, but it feels like a delay. On
  hosts *without* ibus, X-server-keymap switching (setxkbmap) works with no
  such quirk, and run.sh silently skips the ibus wiring.
- **Exit and state saving.** The profile is not saved "at exit" — it is
  written continuously to `userdata/profile/` (bind mount), so nothing is
  lost even if the container dies abruptly. The clean path: closing the
  window (or `docker stop` → SIGTERM) lets Chromium flush and exit
  gracefully. After an unclean kill the entrypoint clears the stale
  singleton lock files so the next start is not blocked by a
  "profile in use on another computer" error. Only a hard power loss
  mid-write can theoretically corrupt the SQLite files; Chromium usually
  recovers on its own, but keep copies of `userdata/` if the data matters.
- **Console noise.** Expect harmless ERROR lines about the system D-Bus,
  systemd and UPower — those daemons don't exist inside the container.
- **Image size** ~1.5 GB (the browser binary alone is ~300 MB; the rest is
  libraries, fonts and Mesa).
- **Downloads** land in `userdata/downloads/` (`~/Downloads` is symlinked
  there by the entrypoint).
- **GPU acceleration** works with Intel/AMD hosts (`/dev/dri` passed
  automatically when present). NVIDIA hosts additionally need
  nvidia-container-toolkit (not wired yet — see todo.md).
- **Audio** requires a PulseAudio-compatible socket (PulseAudio or
  PipeWire-pulse, the default on modern Debian). Chromium talks ALSA inside
  the container, routed through the ALSA-pulse plugin to the host socket.

## Security notes

- The container is not a security boundary against the host here: it
  touches the X server, the session D-Bus, ibus and PulseAudio sockets, and
  runs with SYS_ADMIN. Treat the whole setup as "the browser is as
  privileged as a native app would be".
- The `.deb` is fetched over HTTPS from the official GitHub releases of
  deemru/Chromium-Gost; `fetch.sh` validates it is a well-formed ar
  archive (guards against truncated downloads) but does not verify a
  publisher signature (upstream publishes none) — see todo.md.
