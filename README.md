# XAU//TERM Database

Repository ini adalah **source of truth** untuk schema MySQL/TiDB dan migration Drizzle XAU//TERM. Kode aplikasi berada di [`rzzroza/xauterminal`](https://github.com/rzzroza/xauterminal). Aplikasi tidak boleh membuat tabel trading secara ad-hoc.

## Data yang disediakan

Schema mendukung aplikasi MEXC Futures-only:

- `exchange_accounts` menyimpan koneksi akun MEXC Live per user. API key dan API secret yang masuk ke database harus sudah berupa ciphertext AES-256-GCM; plaintext tidak boleh disimpan.
- `direct_auto_configs` menyimpan strategi, symbol, risk gate, candle terakhir, hasil tick, status, dan lease scheduler sehingga auto-trade dapat pulih setelah restart.
- `direct_order_logs` menyimpan audit order otomatis tanpa API secret.
- Tabel backtest dan session menyimpan data aplikasi yang tidak mengeksekusi order exchange.

`exchange` tetap berupa kolom eksplisit untuk integritas data, tetapi provider aktif aplikasi adalah `mexc`. Symbol utama adalah `XAUT_USDT`.

## Repository dan deployment

Setiap perubahan schema dibuat di repository ini terlebih dahulu, direview, lalu disinkronkan ke schema runtime pada repository aplikasi. Migration lama tidak boleh diubah atau dihapus setelah pernah dijalankan. Repository database memiliki GitHub Actions untuk memvalidasi metadata migration pada setiap push dan pull request.

Quality gate otomatis:

```bash
pnpm install --frozen-lockfile
DATABASE_URL=mysql://ci:ci@127.0.0.1:3306/xauterminal pnpm check
```

`pnpm check` memvalidasi schema dan metadata migration; command ini tidak mengubah database production.

## Migration terkontrol

Migration production tidak dijalankan otomatis setiap push karena DDL bisa gagal sebagian, membutuhkan backup, dan tidak dapat membatalkan order exchange yang sudah terjadi. Jalankan secara terkontrol pada environment database yang benar:

```bash
pnpm install --frozen-lockfile
pnpm check
DATABASE_URL='mysql://...' pnpm migrate
```

Sebelum migration:

1. Hentikan sementara auto-trade atau pastikan tidak ada tick yang sedang berjalan.
2. Buat backup atau pastikan point-in-time recovery aktif.
3. Catat migration terakhir pada metadata Drizzle.
4. Jalankan migration dengan user database least-privilege yang memiliki izin DDL.
5. Verifikasi tabel dan kolom baru.
6. Jalankan health check aplikasi dan verifikasi guard Live tanpa mengirim order.
7. Aktifkan kembali scheduler setelah verifikasi selesai.

Migration `0005_remove_demo_rows` bersifat destruktif: migration ini menghapus
baris legacy dengan environment `demo` dari tiga tabel direct sebelum enum
dikunci menjadi `live`-only oleh migration berikutnya. Pastikan backup dan
persetujuan penghapusan sudah ada sebelum menjalankan `pnpm migrate`.

Migration terbaru harus diterapkan sebelum deploy code yang mengandalkan kolom tersebut. Migration `0007_tough_medusa` menambahkan `sessionVersion`, `needsReconciliation`, `orderLinkId` beserta unique index-nya, dan `reconciliationOutcome`, yang dibutuhkan readiness aplikasi. Migration ini juga menaikkan `sessionVersion` semua user ke `1`, sehingga sesi yang sudah ada harus login ulang. Jika schema belum cocok, aplikasi harus fail-closed dan tidak mengirim order.

Migration `0008_odd_peter_quill` menambahkan kolom local-auth (`users.username`, `users.passwordHash`, tabel `auth_login_attempts`) yang dibutuhkan login/registrasi lokal aplikasi. Pada database production saat ini struktur tersebut sudah dibuat lebih dulu oleh migration runtime aplikasi (`0007_local_auth` di repo aplikasi). Sebelum menjalankan `0008`, cocokkan `__drizzle_migrations` dan `information_schema` secara read-only; jika kolom/tabel sudah ada, jangan jalankan ulang DDL-nya — rekonsiliasi atau stamp record migration dengan DBA. Untuk deployment database baru, terapkan `0008` secara normal sebelum deploy kode aplikasi.

Sebelum menjalankan `0007`, cocokkan tabel `__drizzle_migrations` dan kolom/index aktual melalui query read-only. Repository aplikasi pernah memiliki migration bernomor `0005`/`0006` yang berbeda; jika kolom atau index safety sudah ada, **jangan** jalankan `0007` apa adanya atau menghapus migration record. Hentikan dan rekonsiliasi state migration dengan DBA terlebih dahulu. Jangan jalankan DDL pada production sampai backup, state aktual, dan urutan rollout diverifikasi.

Query preflight berikut hanya membaca metadata dan tidak mengambil data akun/order:

```sql
SELECT hash, created_at
FROM `__drizzle_migrations`
ORDER BY created_at;

SELECT table_name, column_name, column_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = DATABASE()
  AND (
    (table_name = 'users' AND column_name = 'sessionVersion') OR
    (table_name = 'direct_auto_configs' AND column_name = 'needsReconciliation') OR
    (table_name = 'direct_order_logs' AND column_name IN ('orderLinkId', 'reconciliationOutcome'))
  )
ORDER BY table_name, column_name;

SELECT index_name, non_unique, seq_in_index, column_name
FROM information_schema.statistics
WHERE table_schema = DATABASE()
  AND table_name = 'direct_order_logs'
  AND index_name = 'direct_order_logs_order_link_idx'
ORDER BY seq_in_index;
```

Jangan bagikan `DATABASE_URL`, credentials, API keys, rows akun, atau order. Cukup kirim output metadata dari query ini untuk menilai jalur migrasi yang benar.

## Operasional auto-trade

GitHub Actions pada repository aplikasi memanggil endpoint `/api/automation/direct-tick` setiap lima menit dengan `AUTOMATION_SECRET`. Job memakai concurrency guard, health check, timeout, dan retry jaringan. Jadwal GitHub dapat terlambat; ini bukan worker real-time.

Tick aplikasi menggunakan lease database untuk mencegah dua instance memproses konfigurasi yang sama. Lease bukan bukti order fill. Timeout atau HTTP 5xx pada MEXC tetap harus direkonsiliasi dari posisi dan riwayat order sebelum retry manual.

## Keamanan

Jangan commit `.env`, `DATABASE_URL`, API key atau secret MEXC, dump produksi, maupun `EXCHANGE_ENCRYPTION_KEY`. API key MEXC bot harus hanya memiliki izin **Read + Trade**, tanpa Withdraw. IP binding disarankan. Simpan encryption key pada secret manager dan siapkan prosedur pemulihan; kehilangan key membuat ciphertext lama tidak dapat dibuka.

`direct_order_logs` adalah audit teknis, bukan sumber kebenaran saldo atau posisi. Saldo, posisi, fee, funding, dan status order harus direkonsiliasi dari MEXC.

## Urutan migration saat ini

```text
0000_initial_users
0001_trade_vault
0002_json_columns_medium
0003_easy_rawhide_kid       # exchange accounts, auto configs, order logs
0004_*                      # scheduler leaseUntil + leaseToken
0005_remove_demo_rows       # hapus baris legacy Demo
0006_*                      # kunci enum environment menjadi live-only
0007_tough_medusa           # kolom safety yang diperiksa aplikasi
0008_odd_peter_quill        # local auth: users.username/passwordHash + auth_login_attempts
```

Nama suffix `0004_*` dapat berbeda antar clone karena Drizzle memberi nama otomatis; nomor, SQL, dan metadata harus tetap sinkron.

## Troubleshooting

Jika aplikasi mengembalikan `DATABASE_REQUIRED`, `DATABASE_URL` belum tersedia dan direct trading harus berhenti. Jika muncul error `leaseUntil` atau `leaseToken` tidak ada, hentikan scheduler, terapkan migration terbaru setelah backup, lalu ulangi smoke test. Jangan menambal tabel production secara manual.
