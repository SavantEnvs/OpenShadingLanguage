# syntax=docker/dockerfile:1.7
#
# Commit-image Dockerfile (SMALL form, PREFERRED) — builds ON TOP of the org C/C++ base
# image (ghcr.io/savantenvs/base). The base already provides debian + clang/llvm +
# libFuzzer/afl++ + the identities + the build-contract ENV, so this only adds the
# per-commit build (built on top of the prebuilt base, rather than building the toolchain in-image).
#
# Build (from the repo root):
#   DOCKER_BUILDKIT=1 docker build -f mayhem/Dockerfile \
#       --build-arg COMMIT=$(git rev-parse HEAD) \
#       [--build-arg SOURCE_DATE_EPOCH=$(date +%s)] \
#       -t mytag .

# The org base, pinned to a fixed DATE-tagged base (YYYYMMDD; shared by all integrations
# minted against it). Use the current dated tag; pin by digest in production: ...base@sha256:<digest>.
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
# SOURCE_DATE_EPOCH stays an ARG (available to build.sh); do NOT bake it as an ENV — an
# empty value breaks clang ("must be a non-negative decimal integer") both here and for
# any in-image rebuild. build.sh unsets it when empty.
ARG SOURCE_DATE_EPOCH

# Sanitizer override: the base exports SANITIZER_FLAGS (ASan+UBSan, halting) as the default.
# To change it for a build (e.g. ASan-only, or add MSan): --build-arg SANITIZER_FLAGS="...".
# Declare it WITHOUT a default (no '='): an undefaulted ARG lets the base ENV flow through to
# build.sh when not passed, and an explicit --build-arg overrides it. (An empty default — `=` —
# would instead shadow the base ENV and silently wipe the sanitizers.)
ARG SANITIZER_FLAGS
# Coverage (optional, off by default): instrument the TEST build to measure how much of the project
# the suite exercises — --build-arg COVERAGE_FLAGS="-fprofile-instr-generate -fcoverage-mapping".
# Empty by default (no effect on the normal oracle build); build.sh appends it to the test build only.
ARG COVERAGE_FLAGS=
# Build parallelism (optional). build.sh falls back to nproc when unset: --build-arg MAYHEM_JOBS=8
ARG MAYHEM_JOBS=

# OSL needs LLVM+clang libs (14..23; Debian trixie ships 19, matching the base clang), flex/bison,
# pugixml, Imath and OpenImageIO >= 3.0. Everything but OpenImageIO comes from apt.
USER root
RUN [ -n "$SOURCE_DATE_EPOCH" ] && repro-sources-list.sh || true ; \
    apt-get update && apt-get install -yq --no-install-recommends \
        llvm-19-dev libclang-19-dev libclang-cpp19-dev libpolly-19-dev \
        flex bison libpugixml-dev libimath-dev libopenexr-dev robin-map-dev libfmt-dev libexpat1-dev libyaml-cpp-dev \
        libtiff-dev libjpeg62-turbo-dev libpng-dev zlib1g-dev libzstd-dev libedit-dev libxml2-dev \
 && rm -rf /var/lib/apt/lists/*

# OpenImageIO 3.x requires OpenColorIO >= 2.3; Debian ships 2.1. Build it static from a pinned
# release (its own pinned helper deps pystring/minizip-ng are fetched by its build, once, here,
# and installed next to it: a static OpenColorIO's CMake config needs them).
ARG OCIO_VER=2.3.2
ARG OCIO_SHA256=6bbf4e7fa4ea2f743a238cb22aff44890425771a2f57f62cece1574e46ceec2f
RUN d=/opt/toolchains/deps/opencolorio-${OCIO_VER} && mkdir -p "$d/src" /tmp/dep-build \
 && curl -fsSL -o /tmp/dep.tgz \
      https://github.com/AcademySoftwareFoundation/OpenColorIO/archive/refs/tags/v${OCIO_VER}.tar.gz \
 && echo "${OCIO_SHA256}  /tmp/dep.tgz" | sha256sum -c - \
 && tar -xzf /tmp/dep.tgz --strip-components=1 -C "$d/src" \
 && cmake -S "$d/src" -B /tmp/dep-build -G Ninja -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="$d" -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=OFF \
      -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
      -DCMAKE_C_FLAGS="-O2 -g -gdwarf-3" -DCMAKE_CXX_FLAGS="-O2 -g -gdwarf-3" \
      -DOCIO_BUILD_APPS=OFF -DOCIO_BUILD_TESTS=OFF -DOCIO_BUILD_GPU_TESTS=OFF \
      -DOCIO_BUILD_PYTHON=OFF -DOCIO_BUILD_DOCS=OFF -DOCIO_BUILD_OPENFX=OFF \
      -DOCIO_WARNING_AS_ERROR=OFF -DOCIO_INSTALL_EXT_PACKAGES=MISSING \
 && cmake --build /tmp/dep-build -j"$(nproc)" && cmake --install /tmp/dep-build \
 && cp -a /tmp/dep-build/ext/dist/. "$d/" \
 && cd / && rm -rf /tmp/dep-build /tmp/dep.tgz && chmod -R a+rX "$d"

# Debian ships OpenImageIO 2.5, OSL requires >= 3.0: build it once, static, from a pinned commit
# (v3.1.20.0) into /opt/toolchains/deps (SPEC 6.2 item 19). Uninstrumented, -gdwarf-3.
ARG OIIO_VER=3.1.20.0
ARG OIIO_COMMIT=bef294b52f55252498a2170e092e755826b9095a
ARG OIIO_SHA256=f6be6bc043c27a22eed208acc49b19dd860125d886fe79de7db5358f4173f62b
RUN d=/opt/toolchains/deps/openimageio-${OIIO_VER} && mkdir -p "$d/src" /tmp/dep-build \
 && curl -fsSL -o /tmp/dep.tgz \
      https://github.com/AcademySoftwareFoundation/OpenImageIO/archive/${OIIO_COMMIT}.tar.gz \
 && echo "${OIIO_SHA256}  /tmp/dep.tgz" | sha256sum -c - \
 && tar -xzf /tmp/dep.tgz --strip-components=1 -C "$d/src" \
 && cmake -S "$d/src" -B /tmp/dep-build -G Ninja -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="$d" -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=OFF \
      -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
      -DCMAKE_C_FLAGS="-O2 -g -gdwarf-3" -DCMAKE_CXX_FLAGS="-O2 -g -gdwarf-3" \
      -DUSE_PYTHON=0 -DUSE_QT=0 -DOIIO_BUILD_TESTS=0 -DOIIO_BUILD_TOOLS=0 -DBUILD_TESTING=0 \
      -DBUILD_DOCS=0 -DINSTALL_DOCS=0 -DINSTALL_FONTS=0 \
      -DUSE_FFMPEG=0 -DUSE_OPENCV=0 -DUSE_OPENVDB=0 -DUSE_PTEX=0 -DUSE_LIBRAW=0 -DUSE_DCMTK=0 \
      -DUSE_GIF=0 -DUSE_HEIF=0 -DUSE_WEBP=0 -DUSE_OPENJPEG=0 -DUSE_JXL=0 -DUSE_LIBUHDR=0 \
      -DUSE_FREETYPE=0 -DUSE_TBB=0 -DUSE_Libheif=0 -DUSE_R3DSDK=0 -DUSE_NUKE=0 -DUSE_PTEX=0 \
      -DUSE_OpenVDB=0 -DUSE_OpenCV=0 -DUSE_Freetype=0 -DUSE_JXL=0 -DUSE_OpenJPEG=0 -DUSE_WebP=0 \
      -DOpenColorIO_ROOT=$(echo /opt/toolchains/deps/opencolorio-*) -DOpenImageIO_BUILD_MISSING_DEPS=none -DSTOP_ON_WARNING=OFF \
 && cmake --build /tmp/dep-build -j"$(nproc)" && cmake --install /tmp/dep-build \
 && cd / && rm -rf /tmp/dep-build /tmp/dep.tgz && chmod -R a+rX "$d" \
 && test ! -e "$d/lib/libOpenImageIO.so"
USER mayhem

# Source enters from the build CONTEXT (the CI checkout): the FULL repo (incl. .git
# history) is copied to /mayhem as `mayhem`; build.sh builds in place.
USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem

# Anything a Dockerfile step materializes into the tree (downloaded fixtures, generated headers,
# vendored deps) MUST be committed or (re)created by build.sh: rlenv's patch grader runs
# `git clean -ffdX` before every graded build, so a gitignored, untracked file is gone by then and
# every honest patch scores zero (SPEC §6.2 item 16; verify-repo.sh checks it).
#
# OPTIONAL compile-cache pre-fill (SPEC §6.2 item 18). Bases minted with /opt/mayhem/ccache/prefill
# run the build under rlenv's pinned ccache, so the patch grader's first (otherwise cold) rebuild is
# warm — this is what keeps large C/C++ targets inside the build time limit. Older bases fall back to
# the plain build; a missing or stale pre-fill only costs a cold cache. Never enable ccache in
# build.sh or via ENV/PATH, and keep the compiler resolving by name (CC=clang) or nothing is cached.
RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi

# Run the project's functional tests at build time IF the repo ships them (mayhem/test.sh is
# optional — omit it only when the repo has no tests meaningful for RL). A failing suite fails the
# image build, so the commit image is guaranteed to build AND pass its own tests.
RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh — repo ships no functional tests"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"

USER mayhem
WORKDIR /mayhem
