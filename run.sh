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

mkdir -p "$DATA_DIR"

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

docker run --rm $([ -t 0 ] && echo -it) \
    --name chromium-gost \
    --user 0 \
    --shm-size=2g \
    -e "DISPLAY=${DISPLAY}" \
    -e "UID=$(id -u)" \
    -v "${XSOCKET}:/tmp/.X11-unix/X0:ro" \
    -v "${XAUTHORITY:-$HOME/.Xauthority}:/home/browseruser/.Xauthority:ro" \
    -v "${DATA_DIR}:/home/browseruser/data" \
    "${GPU_ARGS[@]}" \
    "$IMAGE" "$@"
