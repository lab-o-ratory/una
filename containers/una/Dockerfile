FROM --platform=linux/arm64 debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
      ca-certificates \
      libasound2 \
      libcups2 \
      libfontconfig1 \
      libfreetype6 \
      libstdc++6 \
      zlib1g \
    && rm -rf /var/lib/apt/lists/*

COPY una-jdk27-linux-arm64v8a.tar.gz /tmp/una-jdk27-linux-arm64v8a.tar.gz
RUN mkdir -p /opt/una-jdk \
    && tar -xzf /tmp/una-jdk27-linux-arm64v8a.tar.gz -C /opt/una-jdk \
    && rm /tmp/una-jdk27-linux-arm64v8a.tar.gz

ENV JAVA_HOME=/opt/una-jdk
ENV PATH="/opt/una-jdk/bin:${PATH}"

ENTRYPOINT ["java"]
