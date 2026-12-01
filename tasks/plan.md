# Rencana implementasi MiniChatSDK

## Tujuan dan ruang lingkup

MiniChatSDK adalah Swift Package iOS 12+ yang memberi aplikasi host satu layar chat UIKit melalui dua metode publik. Demo P0 membuktikan pengiriman teks ke server echo lokal, pemulihan koneksi otomatis, dan pengiriman ulang antrean FIFO selama sesi aktif. Aplikasi contoh menguji integrasi package sebagai consumer. Baseline persyaratan dan nomor acceptance mengikuti [MiniChatSDK PRD v0.3.1](../../../Downloads/MiniChatSDK_PRD_v0.3.1.md).

Workspace saat perencanaan masih kosong. Status bootstrap dan bukti aktual tersedia di [catatan kompatibilitas](../docs/compatibility.md). [Daftar pekerjaan](todo.md) berisi 25 tugas P0 dengan kriteria penerimaan, cara verifikasi, dan estimasi jumlah file. Path implementasi dan nama scheme masih usulan. Saat bootstrap M0, simpan salinan PRD sebagai `docs/PRD.md` agar sumber persyaratan ikut tersedia dari clean clone.

## Gate iOS 12 (M0–M1)

Inventaris awal pada 1 Desember 2026 menemukan macOS 27.2.1 (arm64), Xcode 27.2 (27B52), Swift 6.4.2, dan simulator iOS 27.2. Apple mencantumkan deployment iOS 15–27 untuk Xcode 27.2 dan iOS 12–17.5 untuk Xcode 15.4 di macOS Sonoma 14.x. Gunakan Mac atau runner yang mendukung pasangan Xcode 15.4/Sonoma, atau pasangan lain yang secara resmi mendukung deployment iOS 12 dan toolchain package. Akses environment tersebut masih terbuka. [Matriks dukungan Xcode](https://developer.apple.com/xcode/system-requirements/)

- Buktikan build dan link consumer dengan deployment target iOS 12 pada toolchain yang sesuai. Periksa juga target dependency setelah resolve, termasuk API availability dan engine yang benar-benar dipakai di iOS 12. Starscream `4.0.8` adalah kandidat. Pin versi setelah terbukti atau evaluasi satu alternatif jika gagal.
- Jalankan handshake, write, echo, dan disconnect melalui transport WebSocket nyata pada simulator atau perangkat yang tersedia. Catat tiga hasil secara terpisah: build/link target iOS 12, runtime demo yang dipakai, dan runtime iOS 12 bila ada perangkat. Pernyataan `iOS 12 compile verified; runtime not tested` hanya dipakai setelah build terlihat lulus dan runtime iOS 12 memang belum dijalankan.
- T05 adalah batas sebelum ekspansi fitur. Bila toolchain yang sesuai belum tersedia atau transport gagal, catat kondisi spesifik dan lanjutkan pencarian environment atau dependency yang memenuhi target tetap `.iOS(.v12)`. Ulangi build target iOS 12 untuk versi akhir pada T25.

## Keputusan desain dari PRD

| Area | Rencana |
|---|---|
| Integrasi host | Swift tools 5.9 sebagai baseline dengan Swift 5 language mode. `MiniChat.configure(url:)` dan `MiniChat.makeChatViewController()` bersifat throwing dan dipanggil di main thread. Factory mengambil snapshot URL dan membangun graph per controller. Vendor transport tetap internal. |
| State dan arsitektur | Lightweight MVVM dengan initializer injection. `MessageStore` memegang riwayat dan antrean kanonis, `ConnectionManager` memegang state, timer, dan drain, `ChatViewModel` memegang draft dan snapshot, UIKit menangani render dan intents. Mutasi state serial di main queue. |
| Kontrak echo | Satu head in-flight. Matching UUID dan teks pada generation aktif menandai `Sent`, melepas head, dan menambahkan satu incoming bubble secara atomik. Queue disimpan di memori per sesi. |
| Recovery | Maksimal lima retry otomatis dengan jeda 1/2/4/8/16 detik. Deadline connect dan echo masing-masing 10 detik, aktif sebelum handoff ke transport. Matching echo atau idle stabil 10 detik membuktikan kesehatan generation. Manual Retry memulai siklus baru. |
| Lifecycle | Generation dan token unik per timer mengisolasi event terlambat. Background mempertahankan queue dan budget. Hanya generation sebelumnya yang telah terbukti sehat mendapat satu resume langsung. Sesi yang ditutup permanen dibersihkan. |
| UI | UIKit programmatic dan `UITableView` self-sizing. Percakapan MiniChat berbahasa Inggris dengan bubble kiri dan kanan, composer pill, status nyata, keyboard-aware layout, Dynamic Type dan VoiceOver. Gunakan token PRD, fallback light iOS 12 dan warna adaptif iOS 13+. |
| Demo | UIKit consumer dengan referensi SPM lokal relatif dan shared scheme. Node.js + `ws` echo ke koneksi asal, bind loopback default, lockfile dan batas payload. Host menangani navigasi dan error konfigurasi. |

Batas internal adalah 2.000 Swift Characters dan 16 KiB UTF-8 per teks, 64 KiB per frame teks JSON setelah encoding, serta 100 pending termasuk in-flight dan failed. `Sent` mengonfirmasi echo yang cocok. README perlu menjelaskan semantik ini bersama risiko pengiriman ulang di server dan keterbatasan penyimpanan sesi.

## Urutan kerja

| Fase | Tugas | Milestone PRD | Bukti checkpoint |
|---|---|---|---|
| 1. Bootstrap | T01–T03 | M0 dan awal M1 | Toolchain teridentifikasi, Git dan package siap, consumer link via SPM. |
| 2. Gate kompatibilitas | T04–T06 | M1–M2 | Build iOS 12 dan echo nyata terekam, tool kualitas serta test scheme siap. |
| 3. Koneksi awal | T07–T09 | M4, awal M5 dan bagian integrasi M10 | Konfigurasi aman, transport terisolasi, handshake dan connect timeout teruji. |
| 4. Pengiriman FIFO | T10–T12 | M3, M5–M6 | Tiga XCTest inti berjalan. Echo cocok menyelesaikan head sebelum item berikutnya. |
| 5. Pemulihan pengiriman | T13–T15 | M6 dan regresi M11 | ACK timeout, Retry manual, health proof, dan invalidasi timer terbukti. |
| 6. Sesi dan tampilan pesan | T16–T18 | M7–M8 dan regresi M11 | Budget lifecycle teruji deterministik, draft dan snapshot punya owner, chat merender bubble pakai snapshot. |
| 7. Alur chat lengkap | T19–T21 | M9–M10 | Composer, keyboard, scroll, state dan Retry bekerja melalui example app. |
| 8. Kesiapan perangkat | T22–T23 | M10–M11 | Appearance, VoiceOver, Dynamic Type dan interactive pop terverifikasi. |
| 9. Serah terima | T24–T25 | M12 | Bukti seluruh P0, clean clone, README dan riwayat Git siap direview. |

Alur dependensi utama adalah toolchain → consumer dan echo → gate → transport dan koneksi → FIFO dan recovery → integrasi UI → clean clone. Tugas store (T11) dan adapter produksi (T08) dapat berjalan terpisah setelah gate dan kontrak internal tersedia. Perubahan `ConnectionManager` dikerjakan berurutan karena bersinggungan dengan state, retry, timer, dan lifecycle. Milestone adalah target bukti. Jika spike sudah memenuhi sebagian M4, gunakan hasilnya saat menyelesaikan T08 dan hindari commit kosong.

## Peta bukti P0

| Acceptance PRD | Tugas dan bukti utama |
|---|---|
| `GIT-01–02` | T02, T25 — `git log --oneline`, status bersih, akses reviewer, shared scheme dan lockfile. |
| `PKG-01–03`, `API-01–03` | T02–T05, T07, T25 — manifest/product, consumer build/link, API melalui example, UT-11, catatan runtime. |
| `UI-01–09` | T17–T23 — MT-01–09 sesuai area, dengan skenario keyboard, scroll, status dan aksesibilitas. |
| `NET-01–06`, `QUE-01–05` | T04–T05, T08–T17, T21, T23 — WebSocket nyata, UT-01–10 dan UT-12 sesuai area, MT-05–08. |
| `TST-01–03` | T06, T09–T17, T24–T25 — UT-01–03 inti, skenario regresi P0, command/scheme/destination dan hasil aktual. |
| `DOC-01–02`, `EX-01–03` | T03–T05, T07, T21, T24–T25 — demo end-to-end, offline/recovery, quick start dari clean clone. |
| `ARC-01–03`, `QLT-01–03` | T02, T06–T17, T23, T25 — review ownership dan injection, skill Ponytail full, strict lint dan format check. |

## Risiko dan keputusan terbuka

| Risiko atau keputusan | Dampak | Validasi yang direncanakan |
|---|---|---|
| Akses ke environment yang bisa build target iOS 12 | Gate P0 tertahan | T01 mengidentifikasi akses. T05 membuktikan build/link. T25 mengulang pada versi akhir. |
| Starscream 4.0.8 atau dependency transitif tidak memenuhi target | Demo transport dan integrasi package tertahan | Cek manifest tag, lisensi, engine iOS 12, resolve dan build. Exact pin untuk assessment bisa berkonflik dengan pin host. |
| Ketersediaan perangkat runtime iOS 12 | Bukti runtime bisa tetap belum diuji | Cari perangkat pada T01/T25. Catat runtime aktual MT-11 terpisah dari syarat build/link iOS 12. |
| Handshake berulang, no-echo, dan suspend pada retry kelima | Loop recovery atau hilangnya antrean | Fake scheduler memanggil callback batal secara sengaja. UT-05, UT-07, UT-08, dan UT-12 menguji budget, token, state, serta side effect transport. |
| Keyboard atau perubahan tinggi row menggeser histori | Posisi baca hilang | Simpan posisi sebelum update, cek layout/restore pada chat kosong, dekat bawah dan saat membaca histori dalam MT-03/04. |
| Server lokal tak terjangkau dari perangkat fisik | Demo jaringan gagal | Verifikasi loopback simulator. Jika memakai perangkat, uji alamat LAN Mac pada jaringan tepercaya dan kebutuhan izin host demo. |

## Batas scope setelah P0

P1 dipertimbangkan setelah seluruh P0 lulus. PRD mencantumkan persistent outbox, composer yang bertambah tinggi mengikuti jumlah baris, timestamp, heartbeat/reachability, lifecycle lanjutan, jitter, CI, dan bukti visual opsional. Auth, multi-user, lampiran, AI, push, dan ACK/idempotensi produksi berada di luar MVP.

## Syarat siap dikirim

- [ ] Plan sudah direview sebelum implementasi.
- [ ] Semua acceptance P0 ditautkan ke bukti aktual pada hasil T24/T25. Skenario manual dicatat sebagai pass, fail, atau not run dengan device/runtime, toolchain, dan tanggal.
- [ ] Build/link deployment iOS 12, core/regression XCTest, strict lint, format check, dan demo echo/recovery lulus. Status runtime iOS 12 tercatat tersendiri.
- [ ] Reviewer dapat menjalankan demo dari README clean clone dan mengakses repo dengan commit history bertahap.
