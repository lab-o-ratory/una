# mogo

`mogo` is a source-built MongoDB 4.4.18 image for 64-bit Raspberry Pi 4 systems.
The binary targets Armv8-A with CRC32 and is tuned for the Cortex-A72. Clang 21
uses full LTO with LLVM FatLTO objects and LLD; PGO is not used.

The build is intentionally cross-compiled on an x86_64 Debian or Ubuntu host.
It does not run a compiler on the Pi. The resulting container uses
`debian:bookworm-slim` and must be built for `linux/arm64`.

MongoDB 4.4.18 is an old, unsupported release. It is pinned because later
MongoDB ARM64 builds require CPU features beyond the Pi 4's Armv8.0-A cores.
Keep this database bound to a trusted network and use it only with the matching
UniFi Network Application generation.

## Build binary

Install Clang/LLVM 21 and LLD 21 from the LLVM package repository, then install
the AArch64 target sysroot and MongoDB's target development libraries:

```sh
sudo apt-get update
sudo apt-get install -y wget gnupg lsb-release software-properties-common
sudo dpkg --add-architecture arm64
if [ -f /etc/apt/sources.list.d/ubuntu.sources ]; then
  sudo sed -i '/^Types: deb$/a Architectures: amd64' /etc/apt/sources.list.d/ubuntu.sources
  codename=$(lsb_release -cs)
  cat <<EOF | sudo tee /etc/apt/sources.list.d/ubuntu-arm64.sources >/dev/null
Types: deb
URIs: http://ports.ubuntu.com/ubuntu-ports
Suites: $codename $codename-updates $codename-backports $codename-security
Components: main universe multiverse restricted
Architectures: arm64
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
fi
sudo apt-get update
wget -qO /tmp/llvm.sh https://apt.llvm.org/llvm.sh
sudo bash /tmp/llvm.sh 21
sudo apt-get install -y clang-21 lld-21 llvm-21 crossbuild-essential-arm64 \
  python3 python3-dev python3-venv \
  python3-pip libcurl4-openssl-dev:arm64 libssl-dev:arm64 zlib1g-dev:arm64 \
  liblzma-dev:arm64 pkg-config git binutils
```

Then build the archive:

```sh
scripts/build-mongo.sh dist
```

The build needs around 13 GB of working disk space. `MONGO_BUILD_JOBS` defaults
to 8 and can be lowered if the host has less memory.

MongoDB 4.4 imports the removed Python 3.12 `imp` module only to load source
`build.py` files. The build script provides that narrow `imp.load_module` API
through `importlib`, leaving the pinned MongoDB source tree unchanged.

For the Pi 4's Cortex-A72, the cache-line size is 64 bytes. Clang 21 with the
cross libstdc++ headers inferred a 256-byte destructive interference size and
tripped MongoDB 4.4's cache-line assertion. The build defines
`__GCC_DESTRUCTIVE_SIZE=64` for C++ translation units and compiles a static
assertion preflight to verify both standard interference constants are 64.

The build script also applies exact-count, build-only edits to MongoDB's
pinned Boost 1.70 and SpiderMonkey 60 copies: it changes the
`PTHREAD_STACK_MIN` preprocessor guard to `defined(PTHREAD_STACK_MIN)` for
glibc 2.39, fixes Boost's move-assignment typo from `x.that` to `x.that_`, and
fixes SpiderMonkey's move constructor from `rhs.lock` to its `rhs.lock_`
member. It also gives Boost.Log's `lock_access_mode` and Boost.NumericConversion's
three MPL enum types explicit `int` underlying types so Clang 21 accepts Boost
MPL's constant-expression boundary instantiations. Clang C++ units also
pre-include `<cstdint>` because MongoDB's Free Monitoring header names
`std::int32_t` without including that header. Each source replacement must
occur exactly once or the build stops. The pinned MongoDB commit itself is not
changed.

## Build image

Place the generated archive beside this Dockerfile, then build the ARM64 image:

```sh
cp dist/mogo-linux-arm64v8a.tar.gz containers/mogo/
docker buildx build --platform linux/arm64 -t mogo:4.4.18 containers/mogo
```

The default image is dynamically linked against Debian slim libraries. The
optional scratch image is withheld unless a separate fully static build passes
link and runtime checks; a nominal static link flag is not enough to claim
scratch compatibility.
