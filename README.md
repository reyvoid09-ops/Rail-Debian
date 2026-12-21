# Debian 12 SSH Server (Docker)

Image Debian 12 (bookworm) dengan OpenSSH server. Login sebagai `root` memakai password
dari environment variable `SSH_PASSWORD`.

## Docker image (GHCR)

- Image: `ghcr.io/reyvoid09-ops/debian12-ssh:latest`
- Tag lain: `ghcr.io/reyvoid09-ops/debian12-ssh:12`
- Halaman package: <https://github.com/users/reyvoid09-ops/packages/container/package/debian12-ssh>

> Package masih **private**. Agar bisa di-pull publik, ubah visibilitasnya di
> halaman package di atas: **Package settings > Change visibility > Public**.

```bash
docker pull ghcr.io/reyvoid09-ops/debian12-ssh:latest

docker run -d --name debian-ssh \
  -e SSH_PASSWORD='password-root-yang-kuat' \
  -e PORT=2222 \
  -p 2222:2222 \
  ghcr.io/reyvoid09-ops/debian12-ssh:latest

ssh root@localhost -p 2222
```

## Build

```bash
docker build --network=host \
  -t ghcr.io/reyvoid09-ops/debian12-ssh:latest \
  -t ghcr.io/reyvoid09-ops/debian12-ssh:12 .

docker push ghcr.io/reyvoid09-ops/debian12-ssh:latest
docker push ghcr.io/reyvoid09-ops/debian12-ssh:12
```

## Jalankan — pakai port host yang tersedia (sedang tidak listening)

Di dalam container SSH listening mengikuti environment `PORT`.
Bila `PORT` tidak di-set, image memakai default `2222`. Di host, pilih port bebas/available
lalu mapping ke port container (`$PORT`):

```bash
# Cari port host yang tersedia
HOST_PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("",0)); print(s.getsockname()[1]); s.close()')
echo "Menggunakan host port: $HOST_PORT"

docker run -d --name debian-ssh \
  -e SSH_PASSWORD='password-root-yang-kuat' \
  -e PORT=2222 \
  -p "${HOST_PORT}:2222" \
  debian-ssh

docker logs debian-ssh   # berisi "SSH server listening on port 2222 (from PORT env) ..." dst.

ssh root@localhost -p "$HOST_PORT"
```

Alternatif menentukan port host bebas tanpa Python:

```bash
ss -tln                     # cek port yang sedang listening di host
# pilih port yang tidak muncul di daftar di atas, mis. 2222
docker run -d --name debian-ssh -e SSH_PASSWORD='password-root-yang-kuat' -e PORT=2222 -p 2222:2222 debian-ssh
ssh root@localhost -p 2222
```

## Port SSH dari environment `PORT`

Port listening SSH di dalam container mengikuti environment `PORT`.
Platform (Railway/Render/dll.) biasanya mengisi `PORT` otomatis — entrypoint
langsung memakainya. Jika port yang diminta sudah dipakai di dalam container,
entrypoint otomatis naik ke port tersedia berikutnya (maks. 100 percobaan,
pesan di `docker logs`):

```bash
docker run -d --name debian-ssh \
  -e SSH_PASSWORD='password-root-yang-kuat' \
  -e PORT=2222 \
  -p 2222:2222 \
  debian-ssh
ssh root@localhost -p 2222
```

Tanpa `-e PORT=...` sama sekali, container memakai default image `2222`:

```bash
docker run -d --name debian-ssh \
  -e SSH_PASSWORD='password-root-yang-kuat' \
  -p 2222:2222 \
  debian-ssh
```

> Mapping `-p <port-host>:<PORT>` harus sama dengan port listening container,
> seperti yang ditampilkan di `docker logs debian-ssh`.

## Environment variable

| Variable       | Default | Keterangan                                                                 |
|----------------|---------|----------------------------------------------------------------------------|
| `SSH_PASSWORD` | *(acak)* | Password user `root`. Jika kosong, entrypoint membuat password acak 16 karakter dan menampilkannya di log. |
| `PORT`         | `2222`  | Port SSH di dalam container, mengikuti environment `PORT`. Jika `PORT` tidak di-set dipakai `2222`; jika sudah terpakai, otomatis diganti ke port tersedia berikutnya. |

## Catatan

- Base image: `debian:12` (Debian 12 bookworm).
- Host key SSH dibuat unik per-container saat start (`ssh-keygen -A` di entrypoint),
  bukan dibakar ke dalam image.
- Container harus tetap berjalan di foreground secara internal (`sshd -D`);
  gunakan `docker run -d` agar daemon Docker yang menjalankannya di background.
- Jangan commit password asli ke repository; isi `SSH_PASSWORD` saat runtime saja.
