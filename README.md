# 12 · GitHub Actions — CI/CD ke Docker Swarm (AWS)

Lab **CI/CD production-grade ringan** dengan **GitHub Actions**: trunk-based development (wajib PR ke `main`), **reusable workflow**, secret/config lewat **GitHub Secrets & Variables**, lalu deploy aplikasi ticketing ke **cluster Docker Swarm** yang sudah Anda bangun di track [`11-docker-swarm`](../11-docker-swarm/).

> **Mulai belajar step-by-step:** buka [`TUTORIAL.md`](./TUTORIAL.md).

## Prasyarat

- Selesai hands-on **track 11** (cluster 1 Manager + 2 Worker hidup, registry lokal di Manager `:5000`, Traefik, secret Swarm, stack ticketing sudah pernah di-deploy manual).
- Akun GitHub + repo lab (lihat catatan di bawah).
- `ssh`, `scp`, `curl`, `jq`, AWS CLI (untuk mengatur Security Group dari laptop).

## Apa yang Anda bangun

```text
Feature branch ──► Pull Request ──► checks (reusable, tanpa deploy)
                         │
                         ▼ merge
                       main ──► deploy (reusable) ──► SSH Manager
                                                      ├── build + push registry lokal
                                                      └── docker stack deploy
```

## Struktur folder

| Path | Fungsi |
|---|---|
| `TUTORIAL.md` | Panduan hands-on Phase 0–6 |
| `.github/workflows/` | `reusable-swarm.yml`, `pr.yml`, `deploy.yml` |
| `scripts/` | Helper SSH, allowlist SG, build/deploy remote |
| `stack/stack-ticketing.yml` | Stack yang di-upload pipeline (salinan pola track 11) |

## Catatan repo GitHub

GitHub Actions hanya membaca `.github/workflows` di **root repository**. Untuk menjalankan lab ini:

1. Buat repo baru (misalnya `swarm-gha-lab`), atau
2. Push isi folder `12-github-action/` sebagai root repo tersebut.

Jangan mengandalkan workflow di dalam monorepo course kecuali Anda memang memasang workflow di root monorepo (di luar scope lab ini).

## Batasan v1 (disengaja)

- Image di-push ke **registry lokal Manager** (bukan ECR).
- Secret aplikasi tetap di **Docker Swarm secrets** (dibuat di track 11); CI hanya menyimpan kredensial SSH dan variable non-secret.
- Belum memakai OIDC AWS, self-hosted runner, atau multi-repo template terpisah.
