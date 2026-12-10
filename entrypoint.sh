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

# Align ownership of the mounted data dir (skip read-only mounts like the
# .Xauthority bind).
find "$USER_HOME" -maxdepth 1 -not -path "$USER_HOME" | while read -r entry; do
    if [ "$(stat -c %u "$entry")" != "$RUN_UID" ]; then
        chown -R "$RUN_UID:$RUN_UID" "$entry" 2>/dev/null || true
    fi
done

cd "$USER_HOME"
exec runuser -u "$RUN_USER" -- chromium-gost --no-first-run --no-sandbox --password-store=basic "$@"
