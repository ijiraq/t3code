#!/usr/bin/env bash
set -euo pipefail

mkdir -p "${HOME:-/tmp}"
export T3CODE_HOME="${T3CODE_HOME:-${HOME}/.t3}"

# Normalize the optional CANFAR session prefix (for example,
# /session/contrib/XXXX). The session ID is intentionally not a passcode:
# access is granted with the short-lived T3 pairing token minted below.
SKAHA_SESSION_URL_PATH="${SKAHA_SESSION_URL_PATH:-}"
if [ -z "$SKAHA_SESSION_URL_PATH" ] && [ -n "${skaha_sessionid:-}" ]; then
    SKAHA_SESSION_URL_PATH="/session/contrib/${skaha_sessionid}"
fi
PREFIX="${SKAHA_SESSION_URL_PATH:-}"
PREFIX="${PREFIX%/}"

mkdir -p /tmp/nginx/client_body /tmp/nginx/proxy /tmp/nginx/fastcgi /tmp/nginx/uwsgi /tmp/nginx/scgi

# Start T3 Code server internally on loopback port 3773
t3 serve --host 127.0.0.1 --port 3773 --no-browser >/tmp/t3-serve.log 2>&1 &
T3_PID=$!
trap 'kill "$T3_PID" 2>/dev/null || true' EXIT

# Wait until T3 Code accepts local connections
for _ in $(seq 1 30); do
    if curl -fsS http://127.0.0.1:3773/.well-known/t3/environment >/dev/null 2>&1; then
        break
    fi
    sleep 0.5
done

if ! kill -0 "$T3_PID" 2>/dev/null; then
    echo "T3 Code server failed to start; see /tmp/t3-serve.log" >&2
    cat /tmp/t3-serve.log >&2
    exit 1
fi

# Mint a pairing token and save the full CANFAR URL to your persistent home dir
PAIR_OUTPUT=$(t3 pair --ttl 24h --label "CANFAR ${skaha_sessionid:-session}")
TOKEN=$(printf '%s\n' "$PAIR_OUTPUT" | sed -n 's/^Token: //p' | head -n 1)
CANFAR_WORKLOAD_URL="${CANFAR_WORKLOAD_URL:-https://workloads.canfar.net}"
if [ -n "$TOKEN" ]; then
    PAIR_URL="${CANFAR_WORKLOAD_URL%/}${PREFIX}/#token=${TOKEN}"
    echo "$PAIR_URL" > "${HOME}/t3-pair-url.txt"
    echo "T3 Code Pair URL: ${PAIR_URL}"
else
    echo "$PAIR_OUTPUT"
    echo "Warning: could not determine the pairing token; see the full t3 pair output above." >&2
fi

# Generate unprivileged Nginx config on port 5000
cat >/tmp/nginx/nginx.conf <<EOF
worker_processes 1;
pid /tmp/nginx/nginx.pid;
error_log /tmp/nginx/error.log warn;

events {
    worker_connections 1024;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    access_log /tmp/nginx/access.log;

    client_body_temp_path /tmp/nginx/client_body;
    proxy_temp_path /tmp/nginx/proxy;
    fastcgi_temp_path /tmp/nginx/fastcgi;
    uwsgi_temp_path /tmp/nginx/uwsgi;
    scgi_temp_path /tmp/nginx/scgi;

    map \$http_upgrade \$connection_upgrade {
        default upgrade;
        '' close;
    }

    server {
        listen 0.0.0.0:5000;

        location ${PREFIX}/ {
            rewrite ^${PREFIX}/(.*)$ /\$1 break;
            proxy_pass http://127.0.0.1:3773;
            proxy_http_version 1.1;

            proxy_set_header Host \$host;
            proxy_set_header X-Forwarded-Proto https;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection \$connection_upgrade;

            # Rewrite root-relative asset and API paths for subpath hosting
            proxy_set_header Accept-Encoding "";
            sub_filter_types application/javascript text/css;
            sub_filter_once off;
            sub_filter 'href="/' 'href="${PREFIX}/';
            sub_filter 'src="/' 'src="${PREFIX}/';
            sub_filter '"/assets/' '"${PREFIX}/assets/';
        }
    }
}
EOF

exec nginx -c /tmp/nginx/nginx.conf -g "daemon off;"
