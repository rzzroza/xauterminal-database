# XAU//TERM Database

Repository privat ini adalah sumber resmi schema MySQL/TiDB dan migration Drizzle untuk XAU//TERM. Kode aplikasi berada di [`rzzroza/xauterminal`](https://github.com/rzzroza/xauterminal); aplikasi tidak boleh membuat tabel direct trading secara ad-hoc.

## Arsitektur data

Aplikasi memakai dua jalur trading yang terpisah:

- `/live` memakai MT5 bridge dan akun broker.
- `/direct` memakai Bybit v5 REST API dari server aplikasi. API key disimpan sebagai ciphertext AES-256-GCM pada `exchange_accounts`; plaintext tidak boleh masuk database atau browser.

Akun broker MT5 adalah alternatif platform yang sudah tersedia untuk pengguna HP melalui `/live`, sedangkan tabel `exchange_accounts` saat ini hanya menyimpan credential direct Bybit. Kolom `exchange` sengaja tetap eksplisit untuk evolusi provider, tetapi provider baru tidak boleh dianggap didukung hanya karena nilai string dapat disimpan. Adapter baru wajib memiliki flow credential, environment Demo/Live, symbol mapping, precision/quantity, bracket SL/TP, rate-limit behavior, order reconciliation, dan test end-to-end sebelum migration atau UI mengaktifkannya.

Tabel direct trading:

- `exchange_accounts` — satu akun Bybit per user dan environment (`demo` atau `live`), dengan secret terenkripsi dan fingerprint API key.
- `direct_auto_configs` — konfigurasi auto-trade yang tetap ada setelah restart; menyimpan strategi, risk gate, candle terakhir, hasil tick, dan lease scheduler.
- `direct_order_logs` — audit append-only untuk order manual dan otomatis; tidak menyimpan API secret.

`direct_auto_configs.leaseUntil` dan `leaseToken` adalah lease singkat lintas instance. Lease diklaim dengan conditional update, berlaku 180 detik saat tick berjalan, dan dilepas memakai token yang sama. Expiry diperlukan agar worker berikutnya dapat recovery setelah crash; lease bukan jaminan fill atau idempotency exchange.

## Prasyarat dan commands

Gunakan Node.js 20+ dan pnpm 10+.

```bash
pnpm install --frozen-lockfile
cp .env.example .env
# isi DATABASE_URL hanya pada environment terkontrol
pnpm check
pnpm generate
pnpm migrate
```

`pnpm check` memvalidasi metadata migration, bukan koneksi atau isi data produksi. Jalankan `pnpm migrate` hanya dengan backup dan user database least-privilege yang memiliki izin DDL.

## Urutan migration

Migration bersifat ordered dan harus dijalankan dari awal sampai terbaru:

```text
0000_initial_users
0001_trade_vault
0002_json_columns_medium
0003_easy_rawhide_kid       # exchange accounts, auto configs, order logs
0004_*                      # scheduler leaseUntil + leaseToken
```

Nama suffix `0004_*` boleh berbeda antar clone karena Drizzle memberi nama otomatis; nomor, isi SQL, dan `drizzle/meta/` harus tetap sinkron. Repository aplikasi membawa salinan schema/migration untuk build runtime, sedangkan repository ini adalah source of truth. Setiap perubahan schema wajib dibuat di sini lalu disalin/di-merge ke aplikasi sebelum deploy.

Sebelum deploy aplikasi:

1. backup database dan catat migration terakhir pada tabel metadata Drizzle;
2. jalankan migration database terbaru;
3. pastikan `DATABASE_URL` aplikasi menunjuk database yang sama;
4. deploy aplikasi dengan kode yang kompatibel dengan schema tersebut;
5. lakukan smoke test health, overview direct, dan tick Demo.

Jangan menghapus migration lama atau mengubah SQL migration yang sudah pernah diterapkan. Untuk rollback, hentikan order baru/auto-trade, pulihkan backup atau buat forward migration yang aman, lalu verifikasi posisi langsung di Bybit. Jangan mengandalkan rollback kode untuk membatalkan order exchange.

## Operasional direct trading

Aplikasi membutuhkan `DATABASE_URL`, `EXCHANGE_ENCRYPTION_KEY`, dan bila memakai scheduler `AUTOMATION_SECRET`. `DIRECT_LIVE_ENABLED` harus tetap `false` sampai Demo berhasil. API key Bybit sebaiknya hanya memiliki Read + Trade tanpa Withdraw dan disimpan pada sub-akun terpisah.

GitHub Actions memanggil scheduler paling cepat setiap 5 menit. Cron dapat terlambat. Satu tick aplikasi membaca paling banyak 25 config running dan memakai lease 180 detik untuk mencegah cron/manual tick bersamaan. Ini bukan worker real-time dan bukan pengganti monitoring posisi.

Order `POST /v5/order/create` tidak boleh di-retry buta. Timeout dapat berarti order sudah diterima exchange. Rekonsiliasi posisi/riwayat Bybit dan `direct_order_logs` sebelum mengirim ulang. Lease mencegah concurrency pada aplikasi, tetapi tidak mengubah aturan idempotency Bybit dan tidak menjamin order fill.

## Keamanan dan data sensitif

- Jangan commit `.env`, `DATABASE_URL`, API key/secret, password broker, dump produksi, atau `EXCHANGE_ENCRYPTION_KEY`.
- Jangan memberikan izin Withdraw pada API key bot.
- Backup `EXCHANGE_ENCRYPTION_KEY` di secret manager. Rotasi belum otomatis; tanpa key lama ciphertext tidak dapat dibuka dan akun harus dihubungkan ulang.
- `direct_order_logs` adalah audit teknis, bukan sumber kebenaran saldo. Saldo, posisi, fee, funding, dan status order harus direkonsiliasi dari Bybit.
- Batasi akses repository dan database, aktifkan backup/point-in-time recovery bila provider mendukung, dan uji restore secara berkala.

## CI dan troubleshooting

GitHub Actions menjalankan `pnpm install --frozen-lockfile` dan `pnpm check`. Jika check gagal dengan `DATABASE_URL is required`, sediakan URL dummy untuk validasi metadata:

```bash
DATABASE_URL=mysql://ci:ci@127.0.0.1:3306/xauterminal pnpm check
```

Jika aplikasi melaporkan `DATABASE_REQUIRED`, database belum tersedia dan direct trading harus dianggap berhenti. Jika muncul error kolom `leaseUntil`/`leaseToken` belum ada, migration `0004_*` belum diterapkan—hentikan auto-trade, jalankan migration setelah backup, lalu ulangi smoke test. Jangan menghapus tabel atau menambal langsung di production tanpa migration tercatat.

## Quality gate

```bash
pnpm check
git diff --check
DATABASE_URL=mysql://ci:ci@127.0.0.1:3306/xauterminal pnpm generate
```

Maintainer: **rzzroza**. Repository ini privat karena schema menyertai persistence trading; lisensi dan kebijakan akses harus mengikuti repository organisasi.
