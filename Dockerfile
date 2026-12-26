FROM ubuntu:24.04

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git nginx nodejs \
    && rm -rf /var/lib/apt/lists/*

# Install t3 CLI globally so any runtime UID can run it
RUN curl -fsSL https://t3.codes/install.sh | sh \
    && mkdir -p /opt/t3/runtime \
    && mv /root/.t3/runtime/versions /opt/t3/runtime/versions \
    && T3_BINARY=$(find /opt/t3/runtime/versions -mindepth 2 -maxdepth 2 -type f -name t3 | head -n 1) \
    && printf '#!/bin/sh\nexec "%s" "$@"\n' "$T3_BINARY" >/usr/local/bin/t3 \
    && chmod 755 /usr/local/bin/t3 \
    && chmod -R a+rX /opt/t3

# Create CANFAR startup directory
RUN mkdir -p /skaha /tmp/nginx && chmod 1777 /tmp/nginx
COPY startup.sh /skaha/startup.sh
RUN chmod 755 /skaha/startup.sh

WORKDIR /skaha
EXPOSE 5000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD curl -fsS http://127.0.0.1:3773/.well-known/t3/environment >/dev/null || exit 1
ENTRYPOINT ["/skaha/startup.sh"]
