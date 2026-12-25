# UNA Java runtime

This image packages a cross-built OpenJDK 27 server runtime for Raspberry Pi 4
and other AArch64 systems with an Armv8.0-A baseline. The HotSpot build enables
link-time optimization with fat LTO objects and tunes native code for the Pi
4's Cortex-A72. PGO is disabled.

The image is a Debian Bookworm slim runtime, not a UniFi Network Application
distribution. UniFi's controller package is not included. Build the JDK archive
with `scripts/build-openjdk.sh OUTPUT_DIR`, place the generated archive beside
this Dockerfile, then build the image for `linux/arm64`.

The JDK 27 build is experimental for UniFi use: Ubiquiti's published Java
compatibility table names Java 17 and 21 for Network 9 and later. This image is
for runtime experiments and benchmarking, not a claim of vendor support.
