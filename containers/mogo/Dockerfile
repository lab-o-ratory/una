FROM --platform=linux/arm64 debian:bookworm-slim

ARG MONGODB_VERSION=4.4.18
LABEL org.opencontainers.image.title="mogo" \
      org.opencontainers.image.description="MongoDB 4.4.18 for Raspberry Pi 4 Armv8-A" \
      org.opencontainers.image.version="${MONGODB_VERSION}" \
      org.opencontainers.image.architecture="arm64"

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libcurl4 libssl3 libstdc++6 \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 27017 mongodb \
 && useradd --system --uid 27017 --gid mongodb --home-dir /data/db --no-create-home mongodb \
 && mkdir -p /data/db /data/configdb \
 && chown -R mongodb:mongodb /data/db /data/configdb

COPY mogo-linux-arm64v8a.tar.gz /tmp/mogo.tar.gz
RUN tar -xzf /tmp/mogo.tar.gz -C / \
 && rm /tmp/mogo.tar.gz \
 && ldd /usr/local/bin/mongod

VOLUME ["/data/db", "/data/configdb"]
EXPOSE 27017
USER mongodb
ENTRYPOINT ["/usr/local/bin/mongod"]
CMD ["--bind_ip_all", "--dbpath", "/data/db"]
