#!/usr/bin/env bash
# Build (if needed) and run Chromium-Gost in a container, displaying via X11.
set -euo pipefail

cd "$(dirname "$0")"

IMAGE="chromium-gost"
DATA_DIR="$PWD/userdata"

# ---- checks -------------------------------------------------------------
if [ ! -d "artifacts" ] || ! ls artifacts/chromium-gost-*.deb >/dev/null 2>&1; then
    echo "No chromium-gost .deb found in artifacts/. Run ./fetch.sh first." >&2
    exit 1
fi

if [ -z "${DISPLAY:-}" ]; then
    echo "DISPLAY is not set; are you running this from a graphical session?" >&2
    exit 1
fi

# ---- build if the image doesn't exist yet --------------------------------
if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "Building $IMAGE..."
    docker build -t "$IMAGE" .
fi

# ---- X11 access -----------------------------------------------------------
# Authorize local connections (containers) to the X server.
xhost +local: >/dev/null

# ---- optional GPU passthrough ---------------------------------------------
GPU_ARGS=()
if [ -d /dev/dri ]; then
    GPU_ARGS+=(--device /dev/dri)
fi

# Chromium's own sandbox needs to create PID/network/user namespaces; the
# SUID helper can't compensate because root inside the container lacks
# SYS_ADMIN under Docker's default capability set. This lets the real
# Chromium sandbox run, so we don't need --no-sandbox (no warning bar).
DOCKER_ARGS=(--cap-add SYS_ADMIN)

# Bind the X11 socket file itself (not the directory): some setups (e.g. the
# container's own /tmp tmpfs) break directory-level bind mounts of abstract
# namespace sockets, while a direct file bind works reliably.
DISP_NUM="${DISPLAY#:}"
DISP_NUM="${DISP_NUM%%.*}"
XSOCKET="/tmp/.X11-unix/X${DISP_NUM}"
if [ ! -S "$XSOCKET" ]; then
    echo "X11 socket $XSOCKET not found for DISPLAY=$DISPLAY" >&2
    exit 1
fi

mkdir -p "$DATA_DIR"

# ---- host session integration (ibus keyboard layout, audio) ---------------
HOST_UID="$(id -u)"
MOUNT_ARGS=()
ENV_ARGS=(-e "DISPLAY=${DISPLAY}" -e "UID=${HOST_UID}")

# ibus: the host switches keyboard layouts via the ibus daemon (e.g. XFCE +
# ibus with xkb:us / xkb:ru engines), not via the X server keymap. The X
# server's core map stays "us", so a browser that doesn't talk to ibus can
# never receive the other layout. Wire the container to the host ibus:
# mount its private D-Bus socket and point GTK's IM module at it.
ibus_socket="$(ss -xlp 2>/dev/null | awk '/ibus-daemon/ {for (i=1; i<=NF; i++) if ($i ~ /\/.+\.cache\/ibus\/dbus-/) {print $i; exit}}')"
if [ -z "$ibus_socket" ]; then
    # Fallback: newest ibus address file that points at an existing socket.
    for f in $(ls -t "$HOME/.config/ibus/bus/"*-unix-* 2>/dev/null); do
        cand="$(grep -om1 'unix:path=[^ ,]*' "$f" | head -1 | cut -d= -f2)"
        if [ -n "$cand" ] && [ -S "$cand" ]; then
            ibus_socket="$cand"
            break
        fi
    done
fi
if [ -n "$ibus_socket" ] && [ -S "$ibus_socket" ]; then
    MOUNT_ARGS+=(-v "${ibus_socket}:/run/ibus/socket")
    ENV_ARGS+=(
        -e "IBUS_ADDRESS=unix:path=/run/ibus/socket"
        -e "XMODIFIERS=@im=ibus"
        -e "GTK_IM_MODULE=ibus"
    )
    echo "ibus passthrough: $ibus_socket"
else
    echo "no ibus found; layout switching must happen via setxkbmap/XKB" >&2
fi

# Session D-Bus (ibus control, dconf, settings daemons).
if [ -S "/run/user/${HOST_UID}/bus" ]; then
    MOUNT_ARGS+=(-v "/run/user/${HOST_UID}/bus:/run/user/${HOST_UID}/bus")
    ENV_ARGS+=(-e "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${HOST_UID}/bus")
fi

# PulseAudio / PipeWire-pulse socket for sound.
if [ -S "/run/user/${HOST_UID}/pulse/native" ]; then
    MOUNT_ARGS+=(-v "/run/user/${HOST_UID}/pulse:/run/user/${HOST_UID}/pulse")
    ENV_ARGS+=(-e "PULSE_SERVER=unix:/run/user/${HOST_UID}/pulse/native")
    if [ -f "$HOME/.config/pulse/cookie" ]; then
        MOUNT_ARGS+=(-v "$HOME/.config/pulse/cookie:/home/browseruser/.config/pulse/cookie:ro")
    fi
    echo "audio passthrough: pulse socket"
fi

docker run --rm $([ -t 0 ] && echo -it) \
    --name chromium-gost \
    --user 0 \
    --shm-size=2g \
    "${DOCKER_ARGS[@]}" \
    -v "${XSOCKET}:/tmp/.X11-unix/X0:ro" \
    -v "${XAUTHORITY:-$HOME/.Xauthority}:/home/browseruser/.Xauthority:ro" \
    -v "${DATA_DIR}:/home/browseruser/data" \
    "${MOUNT_ARGS[@]}" \
    "${ENV_ARGS[@]}" \
    "${GPU_ARGS[@]}" \
    "$IMAGE" "$@"
