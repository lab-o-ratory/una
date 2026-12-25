#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: $0 <output-dir>" >&2
  exit 2
fi

output_dir=$(realpath -m "$1")
source_ref=8ed32b5c2c68ebe7f8ae2ebe8d23f36037a17dea
source_tag=r4.4.18
work_root=${MONGO_BUILD_ROOT:-"${RUNNER_TEMP:-${TMPDIR:-/tmp}}/mogo-build"}
source_dir="$work_root/mongo"
venv_dir="$work_root/venv"
jobs=${MONGO_BUILD_JOBS:-8}

command -v aarch64-linux-gnu-gcc >/dev/null || {
  echo "missing aarch64-linux-gnu-gcc; install crossbuild-essential-arm64" >&2
  exit 1
}
command -v aarch64-linux-gnu-g++ >/dev/null || {
  echo "missing aarch64-linux-gnu-g++; install crossbuild-essential-arm64" >&2
  exit 1
}
command -v python3 >/dev/null || {
  echo "missing python3" >&2
  exit 1
}

mkdir -p "$work_root" "$output_dir"
if [[ ! -d "$source_dir/.git" ]] || ! git -C "$source_dir" rev-parse --verify HEAD >/dev/null 2>&1; then
  rm -rf "$source_dir"
  git clone --depth=1 --branch "$source_tag" https://github.com/mongodb/mongo.git "$source_dir"
fi
actual_ref=$(git -C "$source_dir" rev-parse HEAD)
if [[ "$actual_ref" != "$source_ref" ]]; then
  echo "expected MongoDB $source_tag at $source_ref, got $actual_ref" >&2
  exit 1
fi

if [[ ! -x "$venv_dir/bin/python" ]]; then
  python3 -m venv "$venv_dir"
fi

# MongoDB 4.4 pins PyYAML 5.4.1. Its isolated build can select Cython 3,
# which removed an API that this PyYAML release expects.
"$venv_dir/bin/python" -m pip install --upgrade pip wheel 'setuptools<81'
"$venv_dir/bin/python" -m pip install 'Cython<3'
CC="${HOST_CC:-gcc}" CXX="${HOST_CXX:-g++}" \
  PIP_NO_BUILD_ISOLATION=1 "$venv_dir/bin/python" -m pip install \
  --no-build-isolation \
  -r "$source_dir/etc/pip/compile-requirements.txt"

build_args=(
  -j"$jobs"
  --disable-warnings-as-errors
  --opt=on
  --ssl
  --use-hardware-crc32=on
  --install-mode=hygienic
  "CC=aarch64-linux-gnu-gcc"
  "CXX=aarch64-linux-gnu-g++"
  "CCFLAGS=-march=armv8-a+crc -mtune=cortex-a72 -flto=8 -ffat-lto-objects"
  "CXXFLAGS=-march=armv8-a+crc -mtune=cortex-a72 -flto=8 -ffat-lto-objects"
  "LINKFLAGS=-flto=8"
  "DESTDIR=$work_root/install"
)

rm -rf "$work_root/install"
mkdir -p "$work_root/install"
(
  cd "$source_dir"
  "$venv_dir/bin/python" buildscripts/scons.py "${build_args[@]}" install-mongod
)

mongod="$work_root/install/bin/mongod"
if [[ ! -x "$mongod" ]]; then
  echo "MongoDB build completed without producing $mongod" >&2
  exit 1
fi

readelf -h "$mongod" | rg -q 'Machine:.*AArch64' || {
  echo "built mongod is not AArch64" >&2
  exit 1
}
readelf -A "$mongod" > "$output_dir/mongod-elf-attributes.txt"

rootfs="$work_root/rootfs"
rm -rf "$rootfs"
mkdir -p "$rootfs/usr/local/bin"
install -m 0755 "$mongod" "$rootfs/usr/local/bin/mongod"
tar -C "$rootfs" -czf "$output_dir/mogo-linux-arm64v8a.tar.gz" .
sha256sum "$output_dir/mogo-linux-arm64v8a.tar.gz" \
  > "$output_dir/mogo-linux-arm64v8a.tar.gz.sha256"

echo "MongoDB source: $source_ref (r4.4.18)"
echo "Target: AArch64 Armv8-A + CRC, tuned for Cortex-A72"
echo "LTO: GCC full LTO with fat LTO objects"
echo "Artifact: $output_dir/mogo-linux-arm64v8a.tar.gz"
