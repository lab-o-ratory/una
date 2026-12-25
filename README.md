# una

ARM64 runtime and database images for experimenting with a self-hosted UniFi Network setup on a Raspberry Pi 4.

This project builds two AArch64 images on Blacksmith's 8-vCPU Ubuntu 24.04 runner:

- `ghcr.io/lab-o-ratory/una`: OpenJDK 27, built with Clang 21/LLVM full FatLTO and LLD for Armv8.0-A / Cortex-A72.
- `ghcr.io/lab-o-ratory/unac`: `lscr.io/linuxserver/unifi-network-application` derived to run on `una`'s OpenJDK 27 runtime.
- `ghcr.io/lab-o-ratory/mogo`: MongoDB 4.4.18, built with Clang 21/LLVM full FatLTO and LLD for Armv8.0-A / Cortex-A72.

The builds are cross-compiled on x86_64. They are never compiled on the Pi. They do not use PGO or a profiling run. The initial Mongo image uses Debian slim; a `scratch` image can be added after a fully static build is verified.

## Compatibility notes

The `una` image is a custom JDK runtime. It does not contain Ubiquiti's UniFi application package. Java 27 is an experimental target for this project; Ubiquiti's published compatibility table for Network 9 and later lists Java 17 and 21.

The `mogo` image pins MongoDB 4.4.18 for the Pi 4's Armv8.0-A CPU. MongoDB 4.4 is an old release. UniFi Network 11 moved to PostgreSQL and requires UniFi OS Server, so this Mongo image is for the legacy standalone Network application stack, not Network 11.

## Build locally

The scripts expect an x86_64 Debian or Ubuntu build host with an AArch64 cross-toolchain and the target development libraries installed. See each container README for exact packages.

```sh
scripts/build-openjdk.sh dist
scripts/build-mongo.sh dist
```

Build outputs are tar archives in `dist/`. The GitHub Actions workflow runs both builds on `blacksmith-8vcpu-ubuntu-2404`, packages the runtime images, and publishes them to GHCR on pushes to `main` and version tags.

## Containers

The runtime images use `debian:bookworm-slim`. Container tags include the pinned software version and target, for example `27-arm64v8a` and `4.4.18-arm64v8a`.

See [Una build details](containers/una/README.md) and [Mogo build details](containers/mogo/README.md).
