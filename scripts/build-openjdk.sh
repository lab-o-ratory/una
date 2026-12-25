#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
  echo "usage: $0 OUTPUT_DIR" >&2
  exit 2
fi

OUT_DIR=$(mkdir -p "$1" && cd "$1" && pwd)
WORK_DIR=${BUILD_WORK_DIR:-${RUNNER_TEMP:-/tmp}/una-openjdk27-build}
BOOT_JDK=${BOOT_JDK:-${JAVA_HOME:-}}
JDK_REPO=https://github.com/openjdk/jdk.git
JDK_TAG=jdk-27+35
JDK_COMMIT=815ff4dc327fe17f2433c7d115a5a503af10f3c4
JOBS=${JOBS:-8}
CLANG_VERSION=${CLANG_VERSION:-21}
CLANG=${CLANG:-clang-${CLANG_VERSION}}
CLANGXX=${CLANGXX:-clang++-${CLANG_VERSION}}
LLD=${LLD:-ld.lld-${CLANG_VERSION}}

if [[ -z "$BOOT_JDK" || ! -x "$BOOT_JDK/bin/java" ]]; then
  echo "BOOT_JDK or JAVA_HOME must point to an x86_64 JDK 26 or 27" >&2
  exit 1
fi
boot_properties=$("$BOOT_JDK/bin/java" -XshowSettings:properties -version 2>&1)
boot_arch=$(awk -F'= ' '/os.arch =/ {print $2; exit}' <<<"$boot_properties")
boot_major=$(awk -F'= ' '/java.specification.version =/ {print $2; exit}' <<<"$boot_properties")
if [[ $boot_arch != x86_64 && $boot_arch != amd64 ]]; then
  echo "the boot JDK must run on the x86_64 build host" >&2
  exit 1
fi
if [[ $boot_major != 26 && $boot_major != 27 ]]; then
  echo "JDK 27 requires boot JDK 26 or 27; found $boot_major" >&2
  exit 1
fi

for tool in "$CLANG" "$CLANGXX" "$LLD" git make readelf tar; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "missing build tool: $tool" >&2
    exit 1
  fi
done

mkdir -p "$WORK_DIR"
if [[ ! -d "$WORK_DIR/.git" ]]; then
  git -C "$WORK_DIR" init -q
  git -C "$WORK_DIR" remote add origin "$JDK_REPO"
elif ! git -C "$WORK_DIR" remote get-url origin >/dev/null 2>&1; then
  git -C "$WORK_DIR" remote add origin "$JDK_REPO"
fi
current_commit=$(git -C "$WORK_DIR" rev-parse HEAD 2>/dev/null || true)
if [[ $current_commit != "$JDK_COMMIT" ]]; then
  git -C "$WORK_DIR" fetch --depth 1 origin "refs/tags/$JDK_TAG"
  git -C "$WORK_DIR" checkout --detach FETCH_HEAD
fi
actual_commit=$(git -C "$WORK_DIR" rev-parse HEAD)
if [[ $actual_commit != "$JDK_COMMIT" ]]; then
  echo "unexpected JDK source commit: $actual_commit (expected $JDK_COMMIT)" >&2
  exit 1
fi

cd "$WORK_DIR"
CONF=linux-aarch64-server-release
export CC="$CLANG"
export CXX="$CLANGXX"
export LD="$LLD"
bash configure \
  --with-conf-name="$CONF" \
  --with-boot-jdk="$BOOT_JDK" \
  --with-toolchain-type=clang \
  --openjdk-target=aarch64-linux-gnu \
  --with-jvm-variants=server \
  --with-debug-level=release \
  --enable-headless-only \
  --enable-jvm-feature-link-time-opt \
  --with-extra-cflags='-target aarch64-linux-gnu -march=armv8-a -mtune=cortex-a72 -flto=full -ffat-lto-objects' \
  --with-extra-cxxflags='-target aarch64-linux-gnu -march=armv8-a -mtune=cortex-a72 -flto=full -ffat-lto-objects' \
  --with-extra-ldflags='-target aarch64-linux-gnu -fuse-ld=lld -flto=full' \
  BUILD_CC="$CLANG" \
  BUILD_CXX="$CLANGXX"

make CONF="$CONF" JOBS="$JOBS" images

IMAGE_DIR="$WORK_DIR/build/$CONF/images/jdk"
if [[ ! -x "$IMAGE_DIR/bin/java" ]]; then
  echo "JDK image was not produced at $IMAGE_DIR" >&2
  exit 1
fi
machine=$(readelf -h "$IMAGE_DIR/bin/java" | awk -F: '/Machine:/ {gsub(/^[[:space:]]+/, "", $2); print $2}')
if [[ $machine != AArch64 ]]; then
  echo "unexpected java executable machine: $machine" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
tar -C "$IMAGE_DIR" -czf "$OUT_DIR/una-jdk27-linux-arm64v8a.tar.gz" .
cat >"$OUT_DIR/una-jdk27-build.txt" <<EOF
JDK tag: $JDK_TAG
JDK commit: $JDK_COMMIT
Boot JDK: $("$BOOT_JDK/bin/java" -version 2>&1 | head -n 1)
Compiler: $($CLANG --version | head -n 1)
Linker: $($LLD --version | head -n 1)
Target: AArch64, Armv8.0-A baseline, Cortex-A72 tuning
LTO: LLVM full LTO with FatLTO objects and LLD
Compile flags: -target aarch64-linux-gnu -march=armv8-a -mtune=cortex-a72 -flto=full -ffat-lto-objects
Link flags: -target aarch64-linux-gnu -fuse-ld=lld -flto=full
PGO: disabled
ELF machine: $machine
EOF

file "$IMAGE_DIR/bin/java"
"$BOOT_JDK/bin/java" -version
ls -lh "$OUT_DIR/una-jdk27-linux-arm64v8a.tar.gz"
