FROM technitium/dns-server:latest

USER root

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        iproute2 \
        iputils-ping \
        net-tools \
        dnsutils \
        procps \
        tcpdump \
        curl \
        nano && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /

ENTRYPOINT []

CMD ["/bin/bash"]