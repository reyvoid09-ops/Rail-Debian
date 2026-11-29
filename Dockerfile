FROM debian:12-slim

ARG NODE_VERSION=node

ENV NVM_DIR=/root/.nvm \
    BASH_ENV=/root/.bash_env \
    PATH=/opt/node/bin:${PATH}

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        git \
        libatomic1 \
        nano \
        openssh-server \
        tmux \
        unzip \
        zip \
    && rm -f /etc/ssh/ssh_host_* \
    && rm -rf /var/lib/apt/lists/*

RUN touch "${BASH_ENV}" \
    && curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.41.0/install.sh \
        | PROFILE="${BASH_ENV}" bash \
    && echo 'if [ -s /root/.bash_env ]; then . /root/.bash_env; fi' >> /root/.bashrc \
    && printf '%s\n' 'export NVM_DIR="/root/.nvm"' \
        '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"' \
        > /etc/profile.d/nvm.sh \
    && source "${NVM_DIR}/nvm.sh" \
    && nvm install "${NODE_VERSION}" \
    && nvm alias default "$(nvm current)" \
    && NODE_DIR="$(dirname "$(dirname "$(nvm which default)")")" \
    && ln -s "${NODE_DIR}" /opt/node \
    && node --version \
    && npm --version

RUN printf '%s\n' \
    'Port 22' \
    'AddressFamily any' \
    'ListenAddress 0.0.0.0' \
    'PermitRootLogin yes' \
    'PasswordAuthentication yes' \
    'KbdInteractiveAuthentication no' \
    'PermitEmptyPasswords no' \
    'UsePAM yes' \
    'X11Forwarding no' \
    'PrintMotd no' \
    'Subsystem sftp /usr/lib/openssh/sftp-server' \
    > /etc/ssh/sshd_config

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
COPY railway-usage.js /usr/local/lib/railway-usage.js
COPY usage /usr/local/bin/usage
RUN chmod 0755 /usr/local/bin/docker-entrypoint.sh /usr/local/bin/usage

EXPOSE 22

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
