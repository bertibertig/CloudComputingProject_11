# ppc-test: everything a PowerPC test job needs, without any copyrighted
# content. The Mac OS 9 image and the game data are mounted read-only at
# run time (see ../README.md) and never baked into this image.
FROM debian:bookworm-slim

ARG MACDBG_REF=v0.3.2
ARG CI_UID=1100

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      qemu-system-ppc seabios hfsutils python3 python3-pil bash ca-certificates git procps \
 && rm -rf /var/lib/apt/lists/*

# macdbg (host side: CLI, MCP server, emulator script) for the qemu-vm target.
RUN git clone --depth 1 --branch "$MACDBG_REF" \
      https://github.com/bertibertig/macppc-debug-interface /opt/macdbg \
 && rm -rf /opt/macdbg/.git
ENV PYTHONPATH=/opt/macdbg

COPY bin/ /usr/local/bin/
RUN chmod 755 /usr/local/bin/* \
 && useradd --uid "$CI_UID" --create-home --shell /bin/bash ci

USER ci
WORKDIR /work
