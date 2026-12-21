# The image for every evaluation run and for scoring. See ../EVALUATION.md.
# Both agents get the same compilers and the same fuzzers, already installed,
# so that no run spends tokens on setting them up.
FROM debian:13

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates check clang cmake curl git jq \
        libclang-rt-dev libfmt-dev libpcap-dev libz3-dev lld llvm ninja-build \
        pkg-config procps python3 python3-dev python3-pip python3-venv \
        ripgrep time unzip xz-utils z3 \
    && rm -rf /var/lib/apt/lists/*

ARG GO=1.26.9 NODE=26.15.0 RUST=nightly-2026-10-10
RUN arch=$(dpkg --print-architecture) \
    && curl -fsSL "https://go.dev/dl/go$GO.linux-$arch.tar.gz" | tar -xz -C /usr/local \
    && node_arch=$(echo "$arch" | sed 's/amd64/x64/') \
    && curl -fsSL "https://nodejs.org/dist/v$NODE/node-v$NODE-linux-$node_arch.tar.xz" \
        | tar -xJ -C /usr/local --strip-components=1

ENV RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo \
    PATH=/opt/venv/bin:/opt/cargo/bin:/usr/local/go/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal \
        --default-toolchain "$RUST" -c llvm-tools -c rust-src -c rustfmt -c clippy \
    && host=$(rustc -vV | sed -n 's/^host: //p') \
    && ln -s "$RUST-$host" "/opt/rustup/toolchains/nightly-$host" \
    && cargo install --locked cargo-fuzz@0.13.2 \
    && rm -rf /opt/cargo/registry

# Atheris 3.0.0 is the newest release with source code. It needs Clang to build.
RUN python3 -m venv /opt/venv \
    && CLANG_BIN=/usr/bin/clang pip install --no-cache-dir atheris==3.0.0 coverage hypothesis pytest

# What the projects themselves need: black, then clips and wayfare.
RUN apt-get update && apt-get install -y --no-install-recommends \
        libboost-dev libc++-dev libc++abi-dev libtsl-hopscotch-map-dev nlohmann-json3-dev && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir fastapi==0.136.3 httpx jinja2==3.1.5 sqlmodel==0.0.38 \
        uvicorn==0.40.0 'duckdb>=1.1,<2' numpy pyarrow requests

RUN npm install -g @anthropic-ai/claude-code@2.1.353 @earendil-works/pi-coding-agent@1.10.0
# Not global: Jazzer.js 4.0.0 finds its bug detectors only when npm puts them beside
# @jazzer.js/core, which a global install does not do.
# https://github.com/CodeIntelligenceTesting/jazzer.js/issues/932
RUN npm install --prefix /opt/jazzer --no-audit --no-fund @jazzer.js/core@4.0.0
ENV PATH=/opt/jazzer/node_modules/.bin:$PATH

# What the scoring script needs.
RUN apt-get update && apt-get install -y --no-install-recommends patch rsync \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --create-home --uid 1000 agent \
    && chown -R agent /opt/cargo /opt/venv && mkdir /work && chown agent /work
USER agent
ENV CARGO_HOME=/home/agent/.cargo DISABLE_AUTOUPDATER=1
WORKDIR /work
