FROM --platform=linux/arm64 lscr.io/linuxserver/unifi-network-application:latest

ARG JDK_VERSION=27
LABEL org.opencontainers.image.title="unac" \
      org.opencontainers.image.description="UniFi Network Application derived from linuxserver/unifi-network-application running on una OpenJDK ${JDK_VERSION}" \
      org.opencontainers.image.architecture="arm64" \
      org.opencontainers.image.base.name="lscr.io/linuxserver/unifi-network-application:latest"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
      libasound2t64 \
      libfreetype6 \
      zlib1g \
    && rm -rf /var/lib/apt/lists/*

COPY una-jdk27-linux-arm64v8a.tar.gz /tmp/una-jdk27-linux-arm64v8a.tar.gz
RUN mkdir -p /opt/una-jdk \
    && tar -xzf /tmp/una-jdk27-linux-arm64v8a.tar.gz -C /opt/una-jdk \
    && rm /tmp/una-jdk27-linux-arm64v8a.tar.gz \
    && rm -rf /usr/lib/jvm/* \
    && ln -sf /opt/una-jdk/bin/java /usr/bin/java \
    && ln -sf /opt/una-jdk/bin/keytool /usr/bin/keytool

ENV JAVA_HOME=/opt/una-jdk
ENV PATH="/opt/una-jdk/bin:${PATH}"
