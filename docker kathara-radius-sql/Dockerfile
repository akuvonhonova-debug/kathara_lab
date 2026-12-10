FROM kathara-base-custom

USER root

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        freeradius \
        freeradius-mysql \
        freeradius-utils \
        mariadb-client \
        netcat-openbsd \
        iproute2 \
        iputils-ping \
        procps && \
    rm -rf /var/lib/apt/lists/*