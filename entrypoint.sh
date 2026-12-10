#!/bin/bash
# Container entrypoint: align userdata ownership, exec chromium-gost as the
# unprivileged user. Runs as root (USER root); switches to browseruser here so
# the UID can be matched to the host user at run time (see UID in run.sh).
set -euo pipefail

USER_HOME="/home/browseruser"
RUN_UID="${UID:-1000}"

# Make sure the user exists with the requested UID (recreate if the image's
# browseruser has a different UID than requested).
if ! id -u "$RUN_UID" >/dev/null 2>&1; then
    userdel browseruser 2>/dev/null || true
    useradd -u "$RUN_UID" -s /bin/bash -N browseruser 2>/dev/null || \
        useradd -u "$RUN_UID" -s /bin/bash browseruser
fi
RUN_USER="$(id -nu "$RUN_UID")"

# Downloads default to ~/Downloads, which would be ephemeral; symlink it into
# the persistent volume (before the ownership pass so both dirs get chowned).
if [ ! -L "$USER_HOME/Downloads" ]; then
    rm -rf "$USER_HOME/Downloads"
    ln -s "$USER_HOME/data/downloads" "$USER_HOME/Downloads"
fi
mkdir -p "$USER_HOME/data/downloads"
chown -R "$RUN_UID:$RUN_UID" "$USER_HOME/data/downloads" 2>/dev/null || true

# Align ownership of the mounted data dir (skip read-only mounts like the
# .Xauthority bind).
find "$USER_HOME" -maxdepth 1 -not -path "$USER_HOME" | while read -r entry; do
    if [ "$(stat -c %u "$entry")" != "$RUN_UID" ]; then
        chown -R "$RUN_UID:$RUN_UID" "$entry" 2>/dev/null || true
    fi
done

cd "$USER_HOME"

# Clear stale singleton links left by a previous container that died
# uncleanly. Otherwise Chromium refuses to start ("profile in use on another
# computer") and cannot even show the recovery dialog (no zenity inside).
# Safe here: run.sh enforces a single container with this name, so no second
# live instance can hold the lock.
PROFILE_DIR="$USER_HOME/data/profile"
rm -f "$PROFILE_DIR/SingletonLock" "$PROFILE_DIR/SingletonCookie" "$PROFILE_DIR/SingletonSocket"

# --no-sandbox only when we have no choice (i.e. chrome would run as root);
# as a regular user the real Chromium sandbox engages and the
# "unsupported command-line flag" warning bar stays away.
SANDBOX_FLAGS=()
if [ "$RUN_UID" = "0" ]; then
    SANDBOX_FLAGS+=(--no-sandbox)
fi

# Keep the whole Chromium profile inside the mounted volume so history,
# cookies, session state and certificates survive container removal.
# (Without this the profile would live in ~/.config/chromium-gost inside the
# container and be lost with it.)
exec runuser -u "$RUN_USER" -- chromium-gost --no-first-run --password-store=basic \
    --user-data-dir="$USER_HOME/data/profile" \
    "${SANDBOX_FLAGS[@]}" "$@"
