# Third-party source and licenses

- OpenJDK 27 source: [openjdk/jdk](https://github.com/openjdk/jdk), tag `jdk-27+35`. OpenJDK is licensed under GPLv2 with the Classpath Exception. The image contains a build from that source; this repository does not redistribute the OpenJDK source tree.
- MongoDB Server 4.4.18 source: [mongodb/mongo](https://github.com/mongodb/mongo), tag `r4.4.18` (commit `8ed32b5c2c68ebe7f8ae2ebe8d23f36037a17dea`). MongoDB Community Server is licensed under SSPL. The image contains an unmodified upstream source build with architecture and optimization flags.
- Runtime base: Debian Bookworm slim, distributed under the licenses of its included packages.

Source links and build flags are preserved by the scripts and workflow. Review the upstream license terms before redistributing the resulting images.
