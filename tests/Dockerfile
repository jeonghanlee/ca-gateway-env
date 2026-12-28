# Debian 13 host with real systemd for the service test. The EPICS tree and
# the repository are mounted at run time.
FROM debian:13
RUN apt-get update \
    && apt-get install -y --no-install-recommends systemd systemd-sysv dbus sudo logrotate git make g++ perl python3-minimal \
        libreadline8t64 ca-certificates iproute2 procps \
    && rm -rf /var/lib/apt/lists/*
CMD ["/sbin/init"]
