#!/bin/bash
set -euo pipefail

if [[ -z "${SSH_PASSWORD:-}" ]]; then
    echo "SSH_PASSWORD must be set as a Railway service variable." >&2
    exit 1
fi

printf 'root:%s\n' "${SSH_PASSWORD}" | chpasswd
unset SSH_PASSWORD

install -d -m 0755 /run/sshd
if [[ -n "${RAILWAY_API_TOKEN:-}" ]]; then
    install -m 0600 /dev/null /run/railway-api-token
    printf '%s' "${RAILWAY_API_TOKEN}" > /run/railway-api-token
    unset RAILWAY_API_TOKEN
fi

ssh-keygen -A
/usr/sbin/sshd -t

exec /usr/sbin/sshd -D -e
