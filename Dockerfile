# Debian 12 dengan SSH server
# Password root diatur lewat environment SSH_PASSWORD saat container dijalankan,
# private key outbound (ssh/git keluar) diatur lewat SSH_PRIVATE (/root/.ssh/id_ed25519),
# port SSH mengikuti environment PORT,
# contoh: docker run -d -e SSH_PASSWORD='password-kuat' -e PORT=2222 -p <host_port>:2222 <image>
FROM debian:12

# pipefail agar kegagalan `curl ... | bash -` (NodeSource) menggagalkan build,
# bukan diam-diam lanjut dengan nodejs bawaan Debian.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive \
    PORT=2222 \
    SSH_PASSWORD="" \
    SSH_PRIVATE=""

# Install SSH server, tools pendukung, Node.js 26, dan OpenCode saat build
# agar semua sudah siap dipakai setelah deploy/container start (tanpa
# install di runtime).
# iproute2 (ss) dipakai entrypoint untuk mengecek port yang sedang listening.
# curl, ca-certificates, dan gnupg harus terinstall sebelum setup NodeSource.
# OpenCode: bila command belum ada di PATH, source ~/.bashrc dulu; export
# PATH tetap ditambahkan sebagai fallback karena guard non-interaktif di
# .bashrc Debian menghentikan source lebih awal. Service OpenCode
# dijalankan sebentar lalu dimatikan untuk inisialisasi data/config di
# image; daemon-nya tidak terbawa dari build dan akan start otomatis
# saat opencode pertama kali dijalankan setelah deploy.
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openssh-server \
        iproute2 \
        procps \
        ca-certificates \
        passwd \
        zip \
        unzip \
        tmux \
        wget \
        git \
        curl \
        gnupg \
        libatomic1 && \
    apt-get upgrade -y && \
    curl -fsSL https://deb.nodesource.com/setup_26.x | bash - && \
    apt-get install -y nodejs && \
    curl -fsSL https://opencode.ai/v2/install | bash - && \
    { command -v opencode >/dev/null 2>&1 || source "$HOME/.bashrc" || true; } && \
    export PATH="$HOME/.opencode/bin:$PATH" && \
    opencode service start && \
    sleep 5 && \
    opencode service stop && \
    rm -rf /var/lib/apt/lists/* && \
    mkdir -p /var/run/sshd /run/sshd && \
    # Drop-in config (Include di sshd_config) bisa menimpa setting utama; kosongkan
    rm -f /etc/ssh/sshd_config.d/*.conf && \
    # Izinkan login root dengan password (password di-set dari SSH_PASSWORD di entrypoint)
    sed -i 's/^#*PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config && \
    sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config && \
    sed -i 's/^#*KbdInteractiveAuthentication.*/KbdInteractiveAuthentication yes/' /etc/ssh/sshd_config && \
    sed -i 's/^#*UsePAM.*/UsePAM yes/' /etc/ssh/sshd_config && \
    # Pastikan direktif di atas benar-benar ada bila belum ada di template default
    grep -q '^PermitRootLogin' /etc/ssh/sshd_config || echo 'PermitRootLogin yes' >> /etc/ssh/sshd_config && \
    grep -q '^PasswordAuthentication' /etc/ssh/sshd_config || echo 'PasswordAuthentication yes' >> /etc/ssh/sshd_config && \
    grep -q '^KbdInteractiveAuthentication' /etc/ssh/sshd_config || echo 'KbdInteractiveAuthentication yes' >> /etc/ssh/sshd_config && \
    grep -q '^UsePAM' /etc/ssh/sshd_config || echo 'UsePAM yes' >> /etc/ssh/sshd_config && \
    # Host key unik per-container dibuat oleh entrypoint (ssh-keygen -A), bukan di image
    rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Port SSH mengikuti environment PORT (default image: 2222 bila PORT tidak di-set
# oleh platform/runtime). EXPOSE memakai nilai PORT dari ENV di atas; mapping
# `-p <port-host>:<PORT>` saat `docker run` harus mengikuti PORT aktual container.
EXPOSE ${PORT}

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["/usr/sbin/sshd", "-D", "-e"]
