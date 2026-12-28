#!/bin/bash
set -e

# --- Port SSH ---
# PORT : port listening di dalam container, mengikuti environment PORT
#        (platform seperti Railway/Render mengisinya otomatis).
#        Jika PORT tidak di-set, pakai 2222 (default ENV di Dockerfile).
# Jika port tersebut sudah dipakai/di-listening, cari port tersedia berikutnya.
DEFAULT_PORT=2222
PORT="${PORT:-${DEFAULT_PORT}}"

port_in_use() {
    local port="$1"
    # `ss -tln` menampilkan socket TCP yang sedang listening, mis. 0.0.0.0:2222 atau [::]:2222
    ss -tln 2>/dev/null | grep -qE "[:.]${port}[[:space:]]"
}

# Validasi PORT harus angka 1-65535, jika tidak pakai DEFAULT_PORT
case "$PORT" in
    ''|*[!0-9]*)
        echo "WARNING: PORT='${PORT}' tidak valid, menggunakan ${DEFAULT_PORT}" >&2
        PORT="${DEFAULT_PORT}"
        ;;
esac
if [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
    echo "WARNING: PORT='${PORT}' di luar 1-65535, menggunakan ${DEFAULT_PORT}" >&2
    PORT="${DEFAULT_PORT}"
fi

# Gunakan port tersedia: jika port yang diminta sedang listening, naikkan sampai bebas
requested_port="$PORT"
attempt=0
while port_in_use "$PORT"; do
    attempt=$((attempt + 1))
    if [ "$attempt" -gt 100 ]; then
        echo "ERROR: tidak ditemukan port tersedia dalam 100 percobaan dari ${requested_port}" >&2
        exit 1
    fi
    PORT=$((requested_port + attempt))
done
if [ "$PORT" != "$requested_port" ]; then
    echo "Port ${requested_port} sudah digunakan, SSH akan listening di port tersedia ${PORT}"
fi
export PORT

# Tulis Port pilihan ke sshd_config (directive pertama yang dipakai sshd).
# Hapus juga Port dari drop-in config agar tidak menimpa nilai ini.
sed -i '/^#*Port[[:space:]]/d' /etc/ssh/sshd_config
for f in /etc/ssh/sshd_config.d/*.conf; do
    [ -e "$f" ] || continue
    sed -i '/^#*Port[[:space:]]/d' "$f"
done
echo "Port ${PORT}" >> /etc/ssh/sshd_config

# --- Password root dari SSH_PASSWORD ---
if [ -n "${SSH_PASSWORD:-}" ]; then
    echo "root:${SSH_PASSWORD}" | chpasswd
    echo "Password root berhasil di-set dari SSH_PASSWORD"
else
    # Fallback: generate password acak agar container tetap bisa di-login via password.
    # Password hasil generate ditampilkan di log container (`docker logs <container>`).
    generated="$(head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 16)"
    echo "root:${generated}" | chpasswd
    echo "WARNING: SSH_PASSWORD tidak di-set, password root acak dibuat: ${generated}" >&2
    echo "Set secara eksplisit dengan: docker run -e SSH_PASSWORD='<password>' ..."
fi

# --- Private key outbound dari SSH_PRIVATE ---
# Dipasang di /root/.ssh/id_ed25519 agar ssh/git dari dalam container bisa
# auth ke server lain. Kosong/tidak di-set = tidak ada yang dipasang.
if [ -n "${SSH_PRIVATE:-}" ]; then
    mkdir -p /root/.ssh
    chmod 700 /root/.ssh
    # Nilai dari dashboard platform sering berbentuk literal "\n" satu baris;
    # printf '%b' mengubahnya kembali menjadi newline asli (dan buang \r).
    printf '%b' "${SSH_PRIVATE}" | tr -d '\r' > /root/.ssh/id_ed25519
    chmod 600 /root/.ssh/id_ed25519
    # Key tanpa newline di akhir file ditolak ssh-keygen/libcrypto
    if [ -n "$(tail -c 1 /root/.ssh/id_ed25519)" ]; then printf '\n' >> /root/.ssh/id_ed25519; fi
    if ssh-keygen -y -f /root/.ssh/id_ed25519 -P "" </dev/null > /root/.ssh/id_ed25519.pub 2>/dev/null; then
        chmod 644 /root/.ssh/id_ed25519.pub
        fingerprint="$(ssh-keygen -lf /root/.ssh/id_ed25519.pub 2>/dev/null | awk '{print $2}')"
        echo "SSH_PRIVATE terpasang di /root/.ssh/id_ed25519 (fingerprint: ${fingerprint})"
    else
        rm -f /root/.ssh/id_ed25519 /root/.ssh/id_ed25519.pub
        echo "WARNING: SSH_PRIVATE tidak valid/bukan private key tanpa passphrase, file dihapus; outbound key auth tidak aktif" >&2
    fi
fi

# Host key per-container + direktori privilege separation
mkdir -p /var/run/sshd /run/sshd
if ! ls /etc/ssh/ssh_host_*_key >/dev/null 2>&1; then
    ssh-keygen -A
fi

echo "SSH server listening on port ${PORT} (from PORT env, user: root, auth: password)"

# Jalankan perintah dari CMD (default: sshd -D -e yang membaca Port dari sshd_config)
if [ "$#" -gt 0 ]; then
    exec "$@"
fi
exec /usr/sbin/sshd -D -e
