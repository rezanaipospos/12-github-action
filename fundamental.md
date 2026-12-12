# Fundamental GitHub Actions

Panduan dasar untuk memahami struktur dan perintah yang umum dipakai di file workflow GitHub Actions (`.github/workflows/*.yml`), mulai dari kerangka paling sederhana sampai fitur tingkat produksi.

---

## 1. Struktur Dasar

File workflow selalu berada di `.github/workflows/` dengan ekstensi `.yml` atau `.yaml`. Empat blok inti yang hampir selalu ada:

```yaml
name: CI Pipeline          # Nama yang muncul di tab Actions GitHub

on: [push, pull_request]   # Trigger: kapan workflow ini jalan

jobs:                      # Daftar pekerjaan (default jalan paralel)
  build:                   # ID job (bebas, tanpa spasi)
    runs-on: ubuntu-latest # Jenis mesin (runner)
    steps:                 # Langkah berurutan di dalam job
      - uses: actions/checkout@v4
      - name: Cek versi
        run: echo "Hello Actions"
```

- **`name`** — label workflow di UI GitHub.
- **`on`** — event pemicu (*trigger*).
- **`jobs`** — kumpulan pekerjaan. Setiap job berjalan di mesin virtual baru yang bersih.
- **`steps`** — urutan perintah di dalam satu job (`uses` untuk memakai Action siap pakai, `run` untuk menjalankan perintah shell).

---

## 2. Trigger (`on:`)

Menentukan kapan workflow aktif.

| Trigger | Kegunaan |
|---|---|
| `push:` (`branches`, `tags`, `paths`) | Jalan saat ada commit masuk ke branch/tag tertentu, atau hanya saat file di folder tertentu berubah (`paths: ['app/**']`). |
| `pull_request:` | Jalan saat PR dibuka, di-update, atau di-reopen. Cocok untuk lint, test, dan validasi. |
| `workflow_dispatch:` | Menambahkan tombol **"Run workflow"** manual di UI GitHub (bisa diberi `inputs:` form). |
| `schedule:` (`cron: '0 2 * * *'`) | Jalan terjadwal (zona waktu UTC), misalnya nightly build atau security scan harian. |
| `workflow_call:` | Menjadikan file sebagai **reusable workflow** (template) yang dipanggil oleh workflow lain. |

---

## 3. Kontrol Eksekusi Job & Step

| Keyword | Fungsi |
|---|---|
| `runs-on:` | Pilih OS runner: `ubuntu-latest`, `macos-latest`, `windows-latest`, atau `[self-hosted, linux]` untuk server sendiri. |
| `needs:` | Membuat urutan antar job. Contoh: `needs: [test, lint]` membuat job `deploy` menunggu `test` dan `lint` sukses. |
| `if:` | Kondisi kapan job atau step boleh jalan. Contoh: `if: github.ref == 'refs/heads/main'`, `if: failure()`, atau `if: always()`. |
| `timeout-minutes:` | Batas waktu maksimal job/step (default 360 menit). Set nilai wajar (misalnya `15`) agar job hang tidak membakar kuota runner. |
| `continue-on-error: true` | Workflow tetap lanjut meski step gagal (hanya untuk pemeriksaan non-blocking). |
| `working-directory:` | Mengubah folder kerja default untuk `run:` (contoh: `working-directory: ./app`). |
| `shell:` | Memilih shell (`bash`, `sh`, `pwsh`, `python`). Di Linux default-nya `bash -e {0}` sehingga otomatis berhenti saat ada perintah error. |

---

## 4. `uses:` vs `run:`

- **`uses:`** memanggil Action siap pakai dari Marketplace atau repo sendiri:
  - `actions/checkout@v4` — clone repo ke runner.
  - `actions/setup-node@v4`, `actions/setup-go@v5` — install runtime beserta cache dependency.
  - `actions/cache@v4` — menyimpan cache build agar run berikutnya lebih cepat.
  - `actions/upload-artifact@v4` & `actions/download-artifact@v4` — mengirim file hasil build (binary, laporan test) antar job atau agar bisa diunduh di UI.
  - Pin versi minimal ke tag mayor (`@v4`), atau ke commit SHA penuh untuk keamanan lebih ketat.
- **`run:`** menjalankan perintah shell biasa. Gunakan tanda `|` untuk beberapa baris perintah.

---

## 5. Variabel, Expression `${{ ... }}`, dan Output

| Sumber | Sintaks | Contoh Penggunaan |
|---|---|---|
| **Context GitHub** | `${{ github.sha }}`, `${{ github.ref_name }}`, `${{ github.actor }}` | Commit hash, nama branch, user pemicu. |
| **Secrets** | `${{ secrets.NAMA_SECRET }}` | Password, SSH key, token. Nilainya otomatis di-mask (`***`) di log. |
| **Variables** | `${{ vars.NAMA_VAR }}` | Config non-sensitif (host registry, nama environment). |
| **Env** | `env:` di level workflow / job / step | Variabel lingkungan biasa. Di dalam `run:`, baca sebagai `$NAMA_VAR` (bukan `${{ ... }}` langsung) agar aman dari script injection. |
| **Output antar step/job** | `echo "kunci=nilai" >> "$GITHUB_OUTPUT"` | Mengirim nilai dinamis (misalnya `image_tag`) ke step/job lain lewat `steps.<id>.outputs.<kunci>` atau `needs.<job>.outputs.<kunci>`. |

---

## 6. Fitur Tingkat Produksi

| Keyword | Fungsi |
|---|---|
| **`concurrency:`** | Mencegah dua run bertabrakan. Di PR gunakan `cancel-in-progress: true`; di deploy gunakan `cancel-in-progress: false` agar deploy yang sedang jalan tidak terpotong. |
| **`permissions:`** | Prinsip *least privilege* untuk `GITHUB_TOKEN`. Contoh: `contents: read`, `id-token: write` (wajib untuk OIDC ke AWS/GCP tanpa access key). |
| **`strategy.matrix:`** | Menjalankan satu job berulang dengan kombinasi berbeda secara paralel (misalnya test di beberapa versi Go atau build beberapa service sekaligus). |
| **`environment:`** | Menghubungkan job ke *GitHub Environment* (`staging`, `production`) yang dapat diberi **manual approval** dan secret terpisah per environment. |
| **`services:`** | Menjalankan container pendamping (seperti PostgreSQL atau Redis) di samping job untuk integration test. |
| **`defaults:`** | Mengatur nilai default (`working-directory`, `shell`) untuk seluruh `run:` di workflow atau job. |

---

## 7. Contoh Lengkap (All-in-One)

Contoh berikut menggabungkan seluruh konsep di atas dalam satu workflow:

```yaml
name: Production CI/CD Example

# 1. TRIGGER: kapan workflow ini jalan
on:
  pull_request:
    branches: [main]
    paths: ["app/**", ".github/workflows/**"] # hanya jalan jika folder ini berubah
  push:
    branches: [main]
  workflow_dispatch:                           # tombol manual "Run workflow" di UI
    inputs:
      dry_run:
        description: "Simulasi deploy tanpa eksekusi nyata"
        type: boolean
        default: false
  schedule:
    - cron: "0 2 * * 1"                        # setiap Senin jam 02:00 UTC

# 2. LEAST PRIVILEGE: batasi izin GITHUB_TOKEN
permissions:
  contents: read
  id-token: write                              # contoh jika nanti pakai OIDC cloud

# 3. CONCURRENCY: cegah run bertabrakan
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }} # batal di PR, antre di main

# 4. ENV & DEFAULTS tingkat workflow
env:
  APP_NAME: ticketing-api

defaults:
  run:
    shell: bash
    working-directory: ./app

# 5. JOBS
jobs:
  # --- JOB 1: Test paralel dengan Matrix + Service Container ---
  test:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    strategy:
      fail-fast: false                         # jika 1 versi gagal, versi lain tetap selesai
      matrix:
        go-version: ["1.22", "1.23"]

    # Container pendamping untuk integration test
    services:
      postgres:
        image: postgres:16-alpine
        env:
          POSTGRES_PASSWORD: testpass
          POSTGRES_DB: app_test
        ports:
          - 5432:5432
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5

    steps:
      - name: Checkout kode
        uses: actions/checkout@v4

      - name: Setup Go + cache otomatis
        uses: actions/setup-go@v5
        with:
          go-version: ${{ matrix.go-version }}
          cache: true

      - name: Jalankan unit & integration test
        env:
          DB_URL: postgres://postgres:testpass@localhost:5432/app_test
        run: go test -v ./...

  # --- JOB 2: Build binary, simpan Artifact, kirim Output ---
  build:
    needs: test                                # tunggu job test lulus dulu
    runs-on: ubuntu-latest
    timeout-minutes: 10
    outputs:
      image_tag: ${{ steps.meta.outputs.tag }} # ekspor nilai ke job berikutnya

    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-go@v5
        with:
          go-version: "1.23"

      - name: Buat short SHA sebagai tag
        id: meta
        run: echo "tag=${GITHUB_SHA:0:7}" >> "$GITHUB_OUTPUT"

      - name: Build binary
        run: go build -o dist/${APP_NAME} ./cmd/server

      - name: Upload hasil build sebagai artifact
        uses: actions/upload-artifact@v4
        with:
          name: binary-${{ steps.meta.outputs.tag }}
          path: app/dist/${{ env.APP_NAME }}
          retention-days: 7

  # --- JOB 3: Deploy (hanya di main + GitHub Environment approval) ---
  deploy:
    needs: build
    if: github.ref == 'refs/heads/main' && github.event_name != 'pull_request'
    runs-on: ubuntu-latest
    timeout-minutes: 15
    environment:
      name: production                         # bisa diberi manual approval di GitHub Settings
      url: https://ticketing.example.com

    steps:
      - name: Download artifact dari job build
        uses: actions/download-artifact@v4
        with:
          name: binary-${{ needs.build.outputs.image_tag }}
          path: ./downloaded

      - name: Deploy ke server (pakai Secrets & Variables)
        env:
          DEPLOY_HOST: ${{ secrets.SWARM_HOST }}
          DEPLOY_USER: ${{ secrets.SWARM_USER }}
          REGISTRY: ${{ vars.REGISTRY }}
          TAG: ${{ needs.build.outputs.image_tag }}
          DRY_RUN: ${{ inputs.dry_run || false }}
        run: |
          echo "Target: ${REGISTRY}/${APP_NAME}:${TAG} (dry_run=${DRY_RUN})"
          if [[ "$DRY_RUN" == "true" ]]; then
            echo "Dry run aktif — lewati deploy nyata."
            exit 0
          fi
          # contoh perintah deploy nyata (SSH / docker stack deploy)
          echo "Deploying to ${DEPLOY_USER}@${DEPLOY_HOST}..."

      - name: Notifikasi jika gagal
        if: failure()
        run: echo "Deploy tag ${{ needs.build.outputs.image_tag }} gagal! Cek log."

      - name: Cleanup (selalu jalan)
        if: always()
        run: rm -rf ./downloaded
```

### Ringkasan Alur

- **Saat PR dibuka:** hanya `test` (2 versi Go + Postgres) dan `build` yang jalan; `deploy` dilewati oleh kondisi `if:`.
- **Saat PR di-merge ke `main`:** `test` → `build` (menghasilkan `image_tag` dan artifact) → `deploy` (menunggu approval *Environment* `production` bila diaktifkan, lalu menjalankan deploy dengan `secrets` dan `vars`).

---

## Cara Cepat Membaca Workflow Baru

Saat membuka file workflow yang belum dikenal, baca dengan urutan ini:

1. Lihat **`on:`** untuk tahu kapan file ini aktif.
2. Lihat **`jobs:`** dan **`needs:`** untuk tahu urutan alur (misalnya `test` → `build` → `deploy`).
3. Lihat **`secrets:`**, **`vars:`**, dan **`permissions:`** untuk tahu akses apa yang dipakai.
4. Baca **`steps:`** satu per satu.
