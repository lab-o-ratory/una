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
host_cc=${HOST_CC:-clang-21}
host_cxx=${HOST_CXX:-clang++-21}

for tool in clang-21 clang++-21 ld.lld-21 llvm-ar-21; do
  command -v "$tool" >/dev/null || {
    echo "missing $tool; install Clang/LLVM 21 and LLD 21" >&2
    exit 1
  }
done
command -v python3 >/dev/null || {
  echo "missing python3" >&2
  exit 1
}
command -v "$host_cc" >/dev/null || { echo "missing host C compiler: $host_cc" >&2; exit 1; }
command -v "$host_cxx" >/dev/null || { echo "missing host C++ compiler: $host_cxx" >&2; exit 1; }

mkdir -p "$work_root" "$output_dir"
mkdir -p "$work_root/bin"
cat > "$work_root/bin/aarch64-clang" <<'EOF'
#!/usr/bin/env bash
exec clang-21 --target=aarch64-linux-gnu --gcc-toolchain=/usr "$@"
EOF
cat > "$work_root/bin/aarch64-clang++" <<'EOF'
#!/usr/bin/env bash
exec clang++-21 --target=aarch64-linux-gnu --gcc-toolchain=/usr "$@"
EOF
chmod 0755 "$work_root/bin/aarch64-clang" "$work_root/bin/aarch64-clang++"
export PATH="/usr/lib/llvm-21/bin:$work_root/bin:$PATH"

# Fail early if this LLVM package cannot emit and link a real AArch64 FatLTO
# object. A compiler accepting the switches alone is not enough.
fatlto_probe="$work_root/fatlto-probe.c"
cat > "$fatlto_probe" <<'EOF'
int main(void) { return 0; }
EOF
"$work_root/bin/aarch64-clang" -O2 -flto=full -ffat-lto-objects \
  -c "$fatlto_probe" -o "$work_root/fatlto-probe.o"
readelf -SW "$work_root/fatlto-probe.o" | rg -q '\.llvm\.lto' || {
  echo "Clang did not emit an LLVM FatLTO section" >&2
  exit 1
}
"$work_root/bin/aarch64-clang" -flto=full -ffat-lto-objects -fuse-ld=lld \
  "$work_root/fatlto-probe.o" -o "$work_root/fatlto-probe"
readelf -h "$work_root/fatlto-probe" | rg -q 'Machine:.*AArch64' || {
  echo "LLD FatLTO probe did not link an AArch64 executable" >&2
  exit 1
}
cat > "$work_root/cacheline-probe.cpp" <<'EOF'
#include <new>
static_assert(std::hardware_destructive_interference_size == 64);
static_assert(std::hardware_constructive_interference_size == 64);
EOF
"$work_root/bin/aarch64-clang++" -std=c++17 -march=armv8-a+crc \
  -mtune=cortex-a72 -D__GCC_DESTRUCTIVE_SIZE=64 \
  -c "$work_root/cacheline-probe.cpp" -o "$work_root/cacheline-probe.o"
if [[ ! -d "$source_dir/.git" ]] || ! git -C "$source_dir" rev-parse --verify HEAD >/dev/null 2>&1; then
  rm -rf "$source_dir"
  git clone --depth=1 --branch "$source_tag" https://github.com/mongodb/mongo.git "$source_dir"
fi
actual_ref=$(git -C "$source_dir" rev-parse HEAD)
if [[ "$actual_ref" != "$source_ref" ]]; then
  echo "expected MongoDB $source_tag at $source_ref, got $actual_ref" >&2
  exit 1
fi

# MongoDB 4.4 vendors Boost 1.70, which needs two narrow compatibility fixes
# for current glibc and Clang. Guard each replacement so source drift fails
# closed instead of applying a broad or repeated edit.
python3 - "$source_dir" <<'PY'
import pathlib
import sys

source_dir = pathlib.Path(sys.argv[1])
patches = (
    (
        "src/third_party/boost-1.70.0/boost/thread/pthread/thread_data.hpp",
        "#if PTHREAD_STACK_MIN > 0",
        "#if defined(PTHREAD_STACK_MIN)",
        1,
    ),
    (
        "src/third_party/boost-1.70.0/boost/thread/future.hpp",
        "that_=x.that;",
        "that_=x.that_;",
        2,
    ),
    (
        "src/third_party/mozjs-60/extract/js/src/threading/ExclusiveData.h",
        "mozilla::Move(rhs.lock)",
        "mozilla::Move(rhs.lock_)",
        1,
    ),
    (
        "src/third_party/boost-1.70.0/boost/log/utility/strictest_lock.hpp",
        "enum lock_access_mode\n{",
        "enum lock_access_mode : int\n{",
        1,
    ),
    (
        "src/third_party/boost-1.70.0/boost/numeric/conversion/udt_builtin_mixture_enum.hpp",
        "enum udt_builtin_mixture_enum\n  {",
        "enum udt_builtin_mixture_enum : int\n  {",
        1,
    ),
    (
        "src/third_party/boost-1.70.0/boost/numeric/conversion/int_float_mixture_enum.hpp",
        "enum int_float_mixture_enum\n  {",
        "enum int_float_mixture_enum : int\n  {",
        1,
    ),
    (
        "src/third_party/boost-1.70.0/boost/numeric/conversion/sign_mixture_enum.hpp",
        "enum sign_mixture_enum\n  {",
        "enum sign_mixture_enum : int\n  {",
        1,
    ),
)
for relative_path, old, new, expected_patched_count in patches:
    path = source_dir / relative_path
    text = path.read_text()
    old_count = text.count(old)
    new_count = text.count(new)
    if old_count == 1 and new_count == expected_patched_count - 1:
        path.write_text(text.replace(old, new, 1))
    elif old_count == 0 and new_count == expected_patched_count:
        pass  # Reuse the already-patched private build checkout.
    else:
        raise SystemExit(
            f"expected exactly one unpatched or patched form in {relative_path}; "
            f"found old={old_count}, new={new_count}"
        )
PY

if [[ ! -x "$venv_dir/bin/python" ]]; then
  python3 -m venv "$venv_dir"
fi

# MongoDB 4.4's module loader imports the removed Python 3.12 `imp` module
# only for imp.load_module(..., ('.py', 'r', imp.PY_SOURCE)). Supply that
# narrow legacy API through importlib so the pinned source remains untouched.
pycompat_dir="$work_root/pycompat"
mkdir -p "$pycompat_dir"
cat > "$pycompat_dir/imp.py" <<'PY'
import importlib.util
import sys

PY_SOURCE = 1


def load_module(name, file, pathname, description):
    if description[2] != PY_SOURCE:
        raise ImportError("MongoDB build shim only supports Python source modules")
    spec = importlib.util.spec_from_file_location(name, pathname)
    if spec is None or spec.loader is None:
        raise ImportError("cannot load Python source module: " + pathname)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module
PY
export PYTHONPATH="$pycompat_dir${PYTHONPATH:+:$PYTHONPATH}"

# MongoDB 4.4 pins PyYAML 5.4.1. Its isolated build can select Cython 3,
# which removed an API that this PyYAML release expects.
"$venv_dir/bin/python" -m pip install --upgrade pip wheel 'setuptools<81'
"$venv_dir/bin/python" -m pip install 'Cython<3'
CC="$host_cc" CXX="$host_cxx" \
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
  "CC=$work_root/bin/aarch64-clang"
  "CXX=$work_root/bin/aarch64-clang++"
  "AR=llvm-ar-21"
  "CCFLAGS=-march=armv8-a+crc -mtune=cortex-a72 -flto=full -ffat-lto-objects"
  "CXXFLAGS=-march=armv8-a+crc -mtune=cortex-a72 -flto=full -ffat-lto-objects -D__GCC_DESTRUCTIVE_SIZE=64 -include cstdint -include optional"
  "LINKFLAGS=-flto=full -ffat-lto-objects -fuse-ld=lld"
  "DESTDIR=$work_root/install"
)

rm -rf "$work_root/install"
mkdir -p "$work_root/install"
rm -rf "$source_dir/build/scons"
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
echo "LTO: Clang/LLVM full LTO with FatLTO objects and LLD"
echo "Artifact: $output_dir/mogo-linux-arm64v8a.tar.gz"
