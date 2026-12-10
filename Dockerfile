FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8
# Browser UI language (override with -e LANGUAGE=... if needed)
ENV LANGUAGE=ru

# Runtime dependencies required by the chromium-gost .deb, plus xdg/desktop
# helpers its postinst script insists on (xdg-icon-resource,
# update-desktop-database), fonts for CJK/Cyrillic coverage, and jq/curl for
# the entrypoint's version banner.
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        desktop-file-utils \
        fonts-liberation \
        fonts-noto-cjk \
        jq \
        libasound2 \
        libasound2-plugins \
        libatk-bridge2.0-0 \
        libatk1.0-0 \
        libatspi2.0-0 \
        libcairo2 \
        libcups2 \
        libcurl4 \
        libdbus-1-3 \
        libegl1 \
        libgbm1 \
        libgl1 \
        libgl1-mesa-dri \
        libgles2 \
        libglib2.0-0 \
        libgtk-3-0 \
        libnspr4 \
        libnss3 \
        libpango-1.0-0 \
        libvulkan1 \
        libx11-6 \
        libx11-xcb1 \
        libxcb1 \
        libxcomposite1 \
        libxdamage1 \
        libxext6 \
        libxfixes3 \
        libxkbcommon0 \
        libxrandr2 \
        util-linux \
        wget \
        xdg-utils \
    && rm -rf /var/lib/apt/lists/*

# GTK ibus input-method module: lets the browser follow the host's ibus
# layout switching (e.g. Russian via Super+Space) when the session bus and
# ibus socket are passed through by run.sh.
# libasound2-plugins routes chromium's ALSA output to the host PulseAudio/
# PipeWire socket passed through by run.sh (chromium links libasound, not
# libpulse, so PULSE_SERVER alone is not enough).
RUN apt-get update && apt-get install -y --no-install-recommends \
        ibus-gtk3 \
        libasound2-plugins \
    && rm -rf /var/lib/apt/lists/*

# Make ALSA send everything to the pulse plugin (honours PULSE_SERVER).
RUN printf 'pcm.!default { type pulse }\nctl.!default { type pulse }\n' \
    > /etc/asound.conf

# Install Chromium-Gost from the official .deb (fetched by fetch.sh).
COPY artifacts/chromium-gost-*.deb /tmp/chromium-gost.deb
RUN dpkg -i /tmp/chromium-gost.deb || apt-get -f install -y \
    && rm -f /tmp/chromium-gost.deb \
    && chromium-gost --version

# Non-root user. UID is set at run time by run.sh (userland match against the
# host user) so files in the mounted userdata/ dir stay owned correctly.
RUN useradd -m -s /bin/bash browseruser
USER browseruser
WORKDIR /home/browseruser

COPY entrypoint.sh /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
