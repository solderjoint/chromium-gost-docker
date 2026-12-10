FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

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
        libatk-bridge2.0-0 \
        libatk1.0-0 \
        libatspi2.0-0 \
        libcairo2 \
        libcups2 \
        libcurl4 \
        libdbus-1-3 \
        libgbm1 \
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
