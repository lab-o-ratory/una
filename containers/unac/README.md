# UNAC (UniFi Network Application on una JDK 27)

This image derives from `lscr.io/linuxserver/unifi-network-application:latest`
for `linux/arm64` and replaces its bundled OpenJDK runtime with this repo's
cross-built OpenJDK 27 (`una-jdk27-linux-arm64v8a.tar.gz`).

## What it changes

- Installs the runtime libraries referenced by `una` JDK 27 (`libasound2t64`,
  `libfreetype6`, `zlib1g`).
- Extracts `una-jdk27-linux-arm64v8a.tar.gz` into `/opt/una-jdk`.
- Removes `/usr/lib/jvm/*` from the upstream image and symlinks
  `/usr/bin/java` and `/usr/bin/keytool` (the two Java tools invoked by
  upstream's s6 scripts) to `/opt/una-jdk/bin/`.
- Sets `JAVA_HOME=/opt/una-jdk` and prepends `/opt/una-jdk/bin` to `PATH`.

All upstream s6 services, volumes (`/config`), exposed ports, and environment
variables (`MONGO_*`, `MEM_LIMIT`, `MEM_STARTUP`, etc.) are inherited unchanged.

## Build image

Build the JDK archive with `scripts/build-openjdk.sh dist`, copy it beside
this Dockerfile, then build for `linux/arm64`:

```sh
cp dist/una-jdk27-linux-arm64v8a.tar.gz containers/unac/
docker buildx build --platform linux/arm64 -t ghcr.io/lab-o-ratory/unac:27-arm64v8a containers/unac
```

The JDK 27 runtime is experimental for UniFi use: Ubiquiti's published Java
compatibility table lists Java 17 and 21 for Network 9 and later.
