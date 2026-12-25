# mogo

`mogo` is a source-built MongoDB 4.4.18 image for 64-bit Raspberry Pi 4 systems.
The binary targets Armv8-A with CRC32 and is tuned for the Cortex-A72. GCC full
LTO and fat LTO objects are enabled; PGO is not used.

The build is intentionally cross-compiled on an x86_64 Debian or Ubuntu host.
It does not run a compiler on the Pi. The resulting container uses
`debian:bookworm-slim` and must be built for `linux/arm64`.

MongoDB 4.4.18 is an old, unsupported release. It is pinned because later
MongoDB ARM64 builds require CPU features beyond the Pi 4's Armv8.0-A cores.
Keep this database bound to a trusted network and use it only with the matching
UniFi Network Application generation.

## Build binary

Install the cross compiler and target development libraries on Debian/Ubuntu:

```sh
sudo dpkg --add-architecture arm64
sudo apt-get update
sudo apt-get install -y crossbuild-essential-arm64 python3 python3-dev python3-venv \
  python3-pip libcurl4-openssl-dev:arm64 libssl-dev:arm64 zlib1g-dev:arm64 \
  liblzma-dev:arm64 pkg-config git binutils
```

Then build the archive:

```sh
scripts/build-mongo.sh dist
```

The build needs around 13 GB of working disk space. `MONGO_BUILD_JOBS` defaults
to 8 and can be lowered if the host has less memory.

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
