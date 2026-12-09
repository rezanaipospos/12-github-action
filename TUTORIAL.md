# Tutorial Hands-On GitHub Actions → Docker Swarm (Step-by-Step)

Panduan ini mengajarkan **CI/CD dengan GitHub Actions** yang men-deploy aplikasi ticketing ke **cluster Docker Swarm di AWS** yang sudah Anda bangun di track [`11-docker-swarm`](../11-docker-swarm/).

Anda **tidak** mem-provision EC2 ulang di sini. Fokusnya: trunk-based development (wajib PR), **reusable workflow**, secret terpisah dari YAML aplikasi, dan akses SSH ke Manager yang di-whitelist di Security Group.

> **Repo Actions:** GitHub hanya menjalankan workflow dari root repository. Push isi folder `12-github-action/` sebagai root repo lab tersendiri (misalnya `swarm-gha-lab`), lalu kerjakan phase di bawah di repo itu.

---

## Phase 0 · Prasyarat & Mental Model

**Mengapa:** Pipeline hanya berguna jika target deploy-nya sudah sehat. Course ini melanjutkan Swarm, bukan menggantikannya.

### 0.1 Checklist track 11

Pastikan dari laptop (variabel sama seperti tutorial Swarm):

```bash
export SSH_KEY="../11-docker-swarm/01-cluster/swarm-lab.pem"
export MGR_PUB=$(terraform -chdir=../11-docker-swarm/01-cluster output -raw manager_public_ip)
export MGR_PRIV=$(terraform -chdir=../11-docker-swarm/01-cluster output -raw manager_private_ip)
export SWARM_USER=ubuntu

ssh -i "$SSH_KEY" "${SWARM_USER}@${MGR_PUB}" "docker node ls && docker stack services ticketing && curl -s http://${MGR_PRIV}:5000/v2/_catalog"
```

**Verifikasi:** `docker node ls` menampilkan 1 manager + 2 worker Ready; catalog registry merespons; stack `ticketing` sudah dikenal (atau siap di-deploy ulang oleh pipeline).

Pastikan juga `/home/ubuntu/app-src` ada di Manager (hasil Phase 3 track 11). Pipeline v1 **membangun ulang** dari folder itu dan mengunggah `stack/stack-ticketing.yml` dari repo lab ini.

### 0.2 Trunk-based yang dipakai di lab ini

| Aturan | Alasan |
|---|---|
| Perubahan lewat **feature branch** | `main` tetap bisa di-deploy kapan saja |
| **Pull Request wajib** sebelum masuk `main` | Ada review + status check |
| Workflow `pr` = **check saja** | PR tidak mengubah produksi/lab hidup |
| Workflow `deploy` hanya pada **push ke `main`** | Deploy = akibat merge, bukan akibat push branch fitur |

Anti-pola yang dihindari: commit langsung ke `main`, menyimpan license key / SSH key di file workflow, dan membuka SSH `0.0.0.0/0` sebagai “solusi utama”.

### 0.3 Siapkan repo GitHub lab

Dari laptop, di folder course:

```bash
cd 12-github-action
git init
git add .
git commit -m "lab: GitHub Actions deploy ke Docker Swarm"
```

Buat repo kosong di GitHub, lalu:

```bash
git branch -M main
git remote add origin git@github.com:<USER>/<REPO>.git
git push -u origin main
```

**Verifikasi:** di GitHub → **Actions**, workflow belum jalan sampai ada PR atau push berikutnya; file `.github/workflows/*.yml` terlihat di root repo.

---

## Phase 1 · Akses Runner → Manager (Secrets, Variables, Allowlist SG)

**Mengapa:** GitHub-hosted runner berada di IP publik yang berubah. Manager hanya boleh menerima SSH dari CIDR yang Anda izinkan, dan private key tidak boleh masuk git.

### 1.1 Simpan Secrets di GitHub

Di repo lab: **Settings → Secrets and variables → Actions → Secrets**. Tambahkan:

| Name | Isi |
|---|---|
| `SWARM_SSH_KEY` | Seluruh isi file `11-docker-swarm/01-cluster/swarm-lab.pem` (termasuk baris `BEGIN`/`END`) |
| `SWARM_HOST` | Public IP Manager (`MGR_PUB`) |
| `SWARM_USER` | `ubuntu` |

### 1.2 Simpan Variables (bukan secret)

**Settings → Secrets and variables → Actions → Variables**:

| Name | Contoh | Keterangan |
|---|---|---|
| `REGISTRY` | `10.40.1.x:5000` | **Private IP** Manager + port registry (sama `MGR_PRIV:5000`) |
| `STACK_NAME` | `ticketing` | Opsional; default di skrip = `ticketing` |

Jangan menaruh private key atau license New Relic di Variables. License tetap di **Docker secret** Swarm (`newrelic_license_key`) seperti track 11.

### 1.3 Uji SSH lokal dengan key yang sama

```bash
cd 12-github-action
chmod +x scripts/*.sh
SSH_KEY=../11-docker-swarm/01-cluster/swarm-lab.pem \
  SWARM_HOST="$MGR_PUB" \
  SWARM_USER=ubuntu \
  ./scripts/check-ssh.sh
```

**Verifikasi:** output `[OK] SSH + Swarm Manager + registry lokal siap.`

### 1.4 Allowlist IP untuk GitHub Actions

IP egress runner **dinamis**. Alur lab yang aman dan praktis:

1. Pastikan IP laptop Anda sudah di `allowed_cidr` Security Group (dari Terraform track 11).
2. Jalankan workflow deploy sekali (Phase 4). Jika SSH gagal, buka log step **Show runner egress IP**.
3. Dari laptop, tambahkan IP itu sebagai `/32`:

```bash
# Cari SG lab (nama default prefix swarm-lab)
aws ec2 describe-security-groups \
  --region "${AWS_REGION:-ap-southeast-3}" \
  --filters "Name=group-name,Values=*swarm-lab*" \
  --query 'SecurityGroups[].{Id:GroupId,Name:GroupName}' \
  --output table

# Ganti sg-... dan x.x.x.x dengan nilai dari log Actions
./scripts/allow-ssh-cidr.sh sg-xxxxxxxx x.x.x.x/32 "GHA runner egress"
```

4. Re-run job deploy.

**Verifikasi:** `aws ec2 describe-security-groups --group-ids sg-xxxxxxxx` menampilkan aturan tcp/22 untuk CIDR runner.

> Membuka SSH ke `0.0.0.0/0` mempercepat lab tetapi mengajarkan kebiasaan buruk. Pakai `/32` runner atau CIDR sempit. Cabut lagi di Phase 6.

---

## Phase 2 · Reusable Workflow (Templating Pipeline)

**Mengapa:** Satu definisi job dipakai ulang untuk PR (check) dan `main` (deploy), supaya aturan validasi tidak menyimpang di dua file terpisah.

### 2.1 Baca kontrak `workflow_call`

File [`.github/workflows/reusable-swarm.yml`](./.github/workflows/reusable-swarm.yml) menerima:

| Input / secret | Peran |
|---|---|
| `mode` | `check` atau `deploy` |
| `image_tag` | Tag image (short SHA saat deploy) |
| Secrets SSH | Hanya wajib saat `mode=deploy` |

Pemanggil:

- [`pr.yml`](./.github/workflows/pr.yml) → `mode: check`
- [`deploy.yml`](./.github/workflows/deploy.yml) → `mode: deploy` setelah merge

### 2.2 Apa yang dilakukan mode `deploy`

1. Validasi `stack/stack-ticketing.yml` (tidak ada secret tertanam; `REGISTRY` harus interpolasi).
2. Cetak egress IP runner (bantuan allowlist).
3. `scp` stack + `scripts/remote-build-deploy.sh` ke Manager.
4. SSH menjalankan build di `/home/ubuntu/app-src`, `docker push` ke `$REGISTRY`, lalu `docker stack deploy`.

Build terjadi **di Manager**, bukan di runner, agar push ke registry privat `MGR_PRIV:5000` tidak perlu membuka registry ke internet.

**Verifikasi konsep:** Anda dapat menjelaskan mengapa `pr.yml` tidak memanggil langkah SSH, dan mengapa `REGISTRY` memakai IP privat.

---

## Phase 3 · CI pada Pull Request

**Mengapa:** Setiap perubahan masuk lewat PR agar `main` hanya berisi kode yang sudah lewat status check.

### 3.1 Branch protection di GitHub

Di repo lab: **Settings → Branches → Add branch ruleset / Branch protection** untuk `main`:

- Require a pull request before merging
- Require status checks to pass → pilih check dari workflow **pr** / job **check** (nama muncul setelah PR pertama)
- (Opsional lab) Require approvals = 0 jika Anda latihan sendiri; di tim nyata set ≥ 1

### 3.2 Buat PR latihan

```bash
git checkout -b chore/ci-smoke
# perubahan kecil yang aman, misalnya spasi di README, lalu:
git add README.md
git commit -m "chore: smoke PR untuk status check"
git push -u origin chore/ci-smoke
```

Buka Pull Request ke `main` di UI GitHub.

**Verifikasi:** workflow **pr** berjalan hijau; step *Validate stack* lolos; **tidak** ada step SSH/deploy di log PR.

### 3.3 Merge PR

Merge lewat UI (Create a merge commit atau Squash — pilih satu gaya dan konsisten).

**Verifikasi:** branch `main` di remote memuat commit hasil merge; workflow **deploy** mulai karena `on.push` ke `main`.

---

## Phase 4 · CD setelah Merge ke `main`

**Mengapa:** Deploy adalah konsekuensi merge ke trunk, bukan perintah manual terpisah yang mudah dilupakan.

### 4.1 Pantau workflow deploy

Di **Actions → deploy**:

1. Job `prepare` menulis `image_tag` = 7 karakter pertama SHA.
2. Job `deploy` memanggil reusable `mode=deploy`.
3. Jika gagal di SSH: salin egress IP → Phase 1.4 → **Re-run failed jobs**.

### 4.2 Verifikasi di cluster

```bash
TAG=<tag-dari-log-Actions>   # contoh: a1b2c3d
ssh -i "$SSH_KEY" "${SWARM_USER}@${MGR_PUB}" "
  docker stack services ticketing
  docker service ls --format '{{.Name}} {{.Image}}' | grep ticketing || true
  curl -s http://${MGR_PRIV}:5000/v2/_catalog | jq .
"
```

Uji HTTP lewat Traefik (dari laptop; IP laptop harus diizinkan di SG port 80):

```bash
curl -s -H "Host: ticketing.swarm.local" "http://${MGR_PUB}/api/films" | head
```

**Verifikasi:** service memakai image bertag SHA baru; `/api/films` merespons; tidak ada task terus `Failed` di `docker stack ps ticketing`.

### 4.3 Jika deploy buruk

Pakai pola rollback track 11, misalnya:

```bash
ssh -i "$SSH_KEY" "${SWARM_USER}@${MGR_PUB}" "docker service rollback ticketing_cinema-svc"
```

Atau deploy ulang tag sebelumnya dengan `IMAGE_TAG` lama lewat SSH manual memakai `scripts/remote-build-deploy.sh` yang sudah ada di Manager.

---

## Phase 5 · Secret & Config Hygiene

**Mengapa:** CI yang “berhasil” tetap berbahaya jika kredensial bocor di log, di git, atau di environment container.

### 5.1 Checklist

| Item | Tempat yang benar |
|---|---|
| SSH private key | GitHub Secret `SWARM_SSH_KEY` |
| Host / user SSH | GitHub Secrets |
| `REGISTRY`, nama stack | GitHub Variables |
| `payment_api_key`, `newrelic_license_key` | Docker Swarm secrets (track 11) |
| Banner non-secret | Docker config `app_env_banner` (track 11) |
| Tag image | Input workflow dari git SHA |

### 5.2 Yang tidak boleh

- Menulis pem / license ke `stack-ticketing.yml` atau langkah `run: echo` yang mencetak secret.
- Menyimpan `SWARM_SSH_KEY` di Variables (Variables bisa terbaca lebih longgar di beberapa konteks).
- Commit `*.pem` (sudah di `.gitignore` lab ini).

Uji lokal:

```bash
./scripts/check-stack.sh stack/stack-ticketing.yml
```

**Verifikasi:** skrip keluar 0; sengaja menyisipkan string `password:` di stack membuat skrip gagal (coba di branch terpisah lalu buang perubahan).

---

## Phase 6 · Teardown Akses CI

**Mengapa:** Lab yang selesai tetap meninggalkan lubang jika aturan SG dan secret latihan dibiarkan.

```bash
# Cabut IP runner yang Anda tambahkan di Phase 1.4
./scripts/revoke-ssh-cidr.sh sg-xxxxxxxx x.x.x.x/32
```

Di GitHub: hapus atau rotate Secrets `SWARM_SSH_KEY` / `SWARM_HOST` jika repo akan dipublikasikan atau dibuang.

Cluster EC2 tetap dikelola seperti track 11 — jika sesi lab selesai:

```bash
cd ../11-docker-swarm/01-cluster
terraform destroy
```

**Verifikasi:** describe SG tidak lagi memuat CIDR runner latihan; secret Actions yang tidak dipakai sudah dihapus.

---

## Referensi cepat file lab

| File | Fungsi |
|---|---|
| `.github/workflows/reusable-swarm.yml` | Template pipeline (`check` / `deploy`) |
| `.github/workflows/pr.yml` | CI Pull Request |
| `.github/workflows/deploy.yml` | CD setelah merge `main` |
| `scripts/check-ssh.sh` | Uji SSH + registry dari laptop |
| `scripts/allow-ssh-cidr.sh` / `revoke-ssh-cidr.sh` | Kelola allowlist SSH di SG |
| `scripts/check-stack.sh` | Validasi stack tanpa deploy |
| `scripts/remote-build-deploy.sh` | Build/push/deploy di Manager |
| `stack/stack-ticketing.yml` | Artefak stack yang di-upload pipeline |

Detail perintah Swarm (drain, rollback, monitoring) tetap merujuk [`11-docker-swarm/SWARM-COMMANDS.md`](../11-docker-swarm/SWARM-COMMANDS.md) dan [`TUTORIAL.md`](../11-docker-swarm/TUTORIAL.md).
