#!/usr/bin/env bash
#
# mayhem/build.sh — build OpenShadingLanguage's fuzz harnesses and the oslc/oslinfo pair the
# functional oracle (mayhem/test.sh) runs.
#
# Runs inside the commit image as `mayhem` in /mayhem. The base exports CC/CXX/SANITIZER_FLAGS/
# LIB_FUZZING_ENGINE/DEBUG_FLAGS/STANDALONE_FUZZ_MAIN. OpenImageIO 3.x is prebuilt (static) under
# /opt/toolchains/deps; LLVM/clang 19, pugixml, Imath, flex/bison come from apt. Nothing is fetched.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${STANDALONE_FUZZ_MAIN:=/opt/mayhem/StandaloneFuzzTargetMain.c}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"

OIIO_ROOT=$(echo /opt/toolchains/deps/openimageio-*)
LLVM_ROOT=/usr/lib/llvm-19

# Coverage instrumentation for the library only when sanitizing (an empty SANITIZER_FLAGS gives a
# plain build).
FUZZ_NOLINK=""
[ -n "$SANITIZER_FLAGS" ] && FUZZ_NOLINK="-fsanitize=fuzzer-no-link"

# Shared configure options: static libs, no tests/plugins/shaders/python/qt, LLVM 19 from apt.
common_opts=(
  -DCMAKE_BUILD_TYPE=Release
  -DBUILD_SHARED_LIBS=OFF
  -DOpenImageIO_ROOT="$OIIO_ROOT"
  -DOpenColorIO_ROOT="$(echo /opt/toolchains/deps/opencolorio-*)"
  -DLLVM_ROOT="$LLVM_ROOT"
  -DLLVM_DIRECTORY="$LLVM_ROOT"
  -DOSL_BUILD_TESTS=OFF -DBUILD_TESTING=OFF
  -DOSL_BUILD_PLUGINS=OFF -DOSL_BUILD_SHADERS=OFF
  -DUSE_PYTHON=0 -DUSE_QT=0 -DUSE_PARTIO=0 -DOSL_USE_OPTIX=0
  -DSTOP_ON_WARNING=OFF -DUSE_CCACHE=OFF -DINSTALL_DOCS=OFF
  -DBUILD_MISSING_ROBINMAP=OFF
)

# 1) Sanitized + coverage-instrumented libraries the harnesses link (oslexec, oslcomp, oslquery).
#    oslc is built too: its CMake link line is the authoritative list of the static OIIO/clang/LLVM
#    dependencies, reused below to link the harnesses.
FB="$SRC/build/mayhem-fuzz"
cmake -S . -B "$FB" "${common_opts[@]}" -G "Unix Makefiles" \
  -DCMAKE_C_FLAGS="$SANITIZER_FLAGS $FUZZ_NOLINK $DEBUG_FLAGS" \
  -DCMAKE_CXX_FLAGS="$SANITIZER_FLAGS $FUZZ_NOLINK $DEBUG_FLAGS"
cmake --build "$FB" -j"$MAYHEM_JOBS" --target oslexec oslcomp oslquery oslnoise oslc

# Libraries after "-o <out>" in oslc's link line: liboslcomp.a + every transitive dependency.
# (Unix Makefiles generator: link.txt holds the command, run from the target's build dir.)
oslc_link=$(find "$FB" -path '*oslc.dir/link.txt' | head -1)
LINKDIR=$(cd "$(dirname "$oslc_link")/../.." && pwd)
DEPLIBS=$(sed -E 's/.* -o [^ ]+ //' "$oslc_link")
LIBDIR=$(dirname "$(find "$FB" -name liboslexec.a | head -1)")
INCS="-I$SRC/src/include -I$FB/include -I$FB/src/include -I$OIIO_ROOT/include"

HFLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -std=c++17 $INCS -DOIIO_HIDE_FORMAT=1"
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$FB/lsan_off.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$FB/standalone_main.o"

link_harness() {
  local name=$1
  $CXX $HFLAGS -c "$SRC/mayhem/harnesses/$name.cpp" -o "$FB/$name.o"
  (cd "$LINKDIR" && $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "$FB/$name.o" "$FB/lsan_off.o" \
     -Wl,--start-group "$LIBDIR"/liboslexec.a "$LIBDIR"/liboslcomp.a "$LIBDIR"/liboslquery.a \
     "$LIBDIR"/liboslnoise.a -Wl,--end-group $DEPLIBS -lpugixml -o "$SRC/$name")
  (cd "$LINKDIR" && $CXX $SANITIZER_FLAGS $DEBUG_FLAGS "$FB/$name.o" "$FB/lsan_off.o" "$FB/standalone_main.o" \
     -Wl,--start-group "$LIBDIR"/liboslexec.a "$LIBDIR"/liboslcomp.a "$LIBDIR"/liboslquery.a \
     "$LIBDIR"/liboslnoise.a -Wl,--end-group $DEPLIBS -lpugixml -o "$SRC/$name-standalone")
}
for h in fuzz_oslquery fuzz_lpe fuzz_oslcomp fuzz_groupspec fuzz_osoload; do
  link_harness "$h"
done

# 2) The functional oracle: oslc + oslinfo with the project's normal flags (separate tree).
TB="$SRC/build/mayhem-test"
cmake -S . -B "$TB" "${common_opts[@]}" -G Ninja \
  -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS"
cmake --build "$TB" -j"$MAYHEM_JOBS" --target oslc oslinfo
