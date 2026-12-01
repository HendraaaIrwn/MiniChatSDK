# Todo MiniChatSDK · PRD v0.3.1

Status bootstrap dan bukti build dicatat di [compatibility.md](../docs/compatibility.md). Baca [rencana](plan.md) untuk gate iOS 12, sumber acceptance, dan peta bukti. Tuntaskan T05 sebelum ekspansi fitur. Jaga commit bertahap sesuai pekerjaan yang selesai dan tambahkan tes bersama perubahan perilakunya.

## Perintah verifikasi

Nama scheme dan destination di bawah berupa variabel yang diisi dari hasil discovery, lalu dicatat dengan nilainya di README. Jalankan `xcodebuild -project Example/MiniChatExample.xcodeproj -list` dan `-showdestinations` dengan scheme yang dipilih. `test_scheme` adalah scheme yang menjalankan `MiniChatSDKTests`.

```bash
# Build consumer pada simulator (sejak T03).
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme "$example_scheme" \
  -destination "$sim_destination" build

# Build/link untuk deployment iOS 12 (environment kompatibel, T05 dan T25).
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme "$example_scheme" \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build

# XCTest dari akar repository dengan test scheme yang telah ditemukan (sejak T06).
xcodebuild -scheme "$test_scheme" -destination "$sim_destination" test
# Untuk tes terfokus, tambah -only-testing:MiniChatSDKTests/<Class>[/<method>].
# Jika memakai shared example scheme, tambah -project Example/MiniChatExample.xcodeproj.

# Pemeriksaan kualitas setelah konfigurasi T06.
swiftformat Sources Tests Example Package.swift --lint
swiftlint lint --strict --config .swiftlint.yml
```

Untuk bukti target iOS 12, ambil juga build settings efektif dengan `-showBuildSettings` dan simpan log compile/link dependency dan consumer. Demo server dijalankan dari `Server/` menggunakan `npm ci` lalu `npm start`. Bukti simulator, build target, dan perangkat dicatat sesuai environment masing-masing.

## Fase 1 · Bootstrap

### T01 — Temukan environment build iOS 12

Tentukan environment yang dapat menjalankan compatibility spike dan mencatat bukti yang dapat diulang.

- [x] Catat macOS, arsitektur, Xcode/Swift, runtime simulator, serta ketersediaan perangkat iOS 12.
- [ ] Konfirmasi akses ke Xcode 15.4/Sonoma atau pasangan lain yang mendukung target iOS 12 (`PKG-03`).
- [x] Verifikasi dengan `sw_vers`, `uname -m`, `xcodebuild -version`, `swift --version`, `xcrun simctl list runtimes`, dan matriks Apple. Catat blocker spesifik jika environment belum dapat diakses.

**Dependensi** Tidak ada. **File** Catatan environment PRD/README yang akan dirujuk saat serah terima. **Ukuran** XS, 1 file catatan.

### T02 — Bootstrap package dan repo Git

Siapkan struktur minimum yang bisa dikonsumsi melalui SPM. Muat Ponytail full sebelum menulis Swift dan catat revisinya jika tersedia.

- [x] Init Git, tambahkan `.gitignore` untuk cache, IDE user state, `node_modules`, dan secrets sebelum commit pertama. Simpan PRD v0.3.1 di `docs/PRD.md` (`GIT-01`, `QLT-01`).
- [x] Root `Package.swift` mendefinisikan product/module `MiniChatSDK`, `.iOS(.v12)`, Swift tools 5.9 sebagai baseline dalam Swift 5 language mode, dan source UIKit minimum untuk spike (`PKG-01`).
- [x] Verifikasi `swift package dump-package`, isi ignore rules, dan commit bootstrap dengan `git log --oneline`. Validasi link consumer dilakukan pada T03/T05.

**Dependensi** T01 untuk baseline toolchain. **File** `.gitignore`, `docs/PRD.md`, `Package.swift`, `Sources/MiniChatSDK/MiniChat.swift`. **Ukuran** M, 4 file.

### T03 — Link package dari consumer UIKit

Tambahkan example minimum dengan AppDelegate yang kompatibel iOS 12 dan jalur untuk membuka controller dari package.

- [x] Example memiliki deployment target 12, shared scheme, relative local SPM reference, dan import `MiniChatSDK`; source internal tetap di package (`PKG-02`, `EX-01`).
- [x] Verifikasi scheme dengan discovery, lalu build/link consumer dan buka controller di simulator. Smoke lokal lulus dengan override iOS 15.0; build/link target iOS 12 dijadwalkan pada T05. Pastikan target simulator dapat dibangun tanpa signing secrets; rekam environment.

**Dependensi** T02. **File** `Example/MiniChatExample.xcodeproj` (project, workspace metadata, shared scheme), `Example/MiniChatExample/AppDelegate.swift`, `Example/MiniChatExample/Info.plist`. **Ukuran** M, 5 file.

### Checkpoint 1 — Bootstrap

- [x] Bukti toolchain tersedia, manifest parse, consumer membuka controller dari SPM, dan commit awal terbaca.
- [x] Jika environment iOS 12 belum bisa digunakan, statusnya tercatat untuk gate T05.

## Fase 2 · Gate kompatibilitas

### T04 — Jalankan server echo lokal

Buat endpoint repeatable untuk spike dan reviewer demo.

- [x] Node.js + `ws` dipasang dari lockfile, bind default `127.0.0.1:8080`, `maxPayload` 64 KiB; frame teks valid di-echo verbatim hanya ke pengirim (`EX-02`).
- [x] Verifikasi `npm ci` dan `npm start`, dua koneksi dengan echo hanya ke pengirim, payload di atas batas ditolak, dan Ctrl+C menutup client serta memungkinkan port dipakai ulang.

**Dependensi** T02. **File** `Server/package.json`, `Server/package-lock.json`, `Server/server.js`. **Ukuran** M, 3 file.

### T05 — Buktikan transport dan deployment iOS 12

Uji Starscream `4.0.8` sebagai kandidat pertama melalui consumer. Evaluasi satu alternatif bila kandidat tidak lolos, tetap pada target `.iOS(.v12)`.

- [x] Periksa manifest tag, dependency transitif Apple, lisensi, Swift tools, dan jalur engine iOS 12. Resolve Starscream 4.0.8 dalam checkout spike.
- [ ] Pin dependency di package setelah build/link target iOS 12 lulus (`PKG-03`).
- [x] Buktikan handshake, write, matching echo, dan disconnect via server T04 pada runtime tersedia (`NET-01`, `EX-02`). Smoke test lulus di iOS 27.2 dengan build override iOS 15.
- [ ] Build dan link consumer pada deployment iOS 12 dengan toolchain yang mendukung. Xcode 27.2 menolak target iOS 12 sebelum kompilasi.
- [ ] Rekam ulang build `generic/platform=iOS` yang lulus dan settings efektif dari toolchain yang kompatibel. Bukti simulator dan percobaan build lokal tersimpan di [catatan kompatibilitas](../docs/compatibility.md). Probe tersedia sebagai patch untuk checkout sementara.

**Dependensi** T01, T03, T04. **File** `Package.swift`, `Package.resolved` consumer, probe atau adapter internal sementara, titik integrasi consumer/facade, catatan bukti gate. **Ukuran** M, hingga 5 file.

### T06 — Aktifkan XCTest dan pemeriksaan kualitas

Siapkan jalur pengujian iOS dan konfigurasi minimal SwiftLint serta Nick Lockwood SwiftFormat.

- [x] XCTest target dijalankan oleh package scheme atau shared example scheme di simulator. Perintah dan tool version aktual tercatat (`TST-03`).
- [x] `.swiftlint.yml` dan `.swiftformat` mencakup source milik proyek, mengecualikan hasil build/vendor, dan memakai default dengan penyesuaian sempit bila diperlukan (`QLT-02`).
- [x] Verifikasi test command di simulator, format check, strict lint, dan build consumer. Catat versi kedua tool dan perbedaan environment bila tool kualitas berjalan di host terpisah.

**Dependensi** T05. **File** `.swiftlint.yml`, `.swiftformat`, `Package.swift`, shared scheme bila dibutuhkan, satu tes smoke/harness. **Ukuran** M, hingga 5 file.

### Checkpoint 2 — Gate kompatibilitas

- [ ] T05 lulus dengan bukti build/link target iOS 12 dan echo nyata. Status runtime iOS 12 tercatat tersendiri.
- [x] XCTest scheme, build consumer, format check, dan strict lint dapat dijalankan.
- [ ] Gate ditinjau sebelum fase fitur.

## Fase 3 · Koneksi awal

### T07 — Finalisasi konfigurasi publik

Buat dua metode throwing main-thread pada `MiniChat` dan endpoint screen minimal yang memanggilnya.

- [x] `configure(url:)` menyimpan URL absolut `ws`/`wss` tanpa side effect jaringan. URL tanpa host, fragment, kredensial, port invalid yang terdeteksi, atau input salah ditolak dan konfigurasi valid sebelumnya dipertahankan (`API-01–02`).
- [x] Factory sebelum configure melempar error recoverable. Tiap controller mendapat snapshot konfigurasi sendiri. Example menyediakan URL default yang dapat diedit, Open Chat, dan alert host (`API-01–03`, `EX-01`).
- [x] Verifikasi UT-11 di main thread pada simulator, build consumer, serta push/present dan alert invalid URL dari host. [Bukti UT-11 dan alur host](../docs/compatibility.md#t07--public-configuration-2026-12-01-wib).
- [x] Verifikasi ulang graph per controller pada build kandidat Starscream saat T18.

**Dependensi** T06. **File** `Sources/MiniChatSDK/MiniChat.swift`, `Chat/ChatViewController.swift`, `Example/MiniChatExample/EndpointViewController.swift`, `Tests/MiniChatSDKTests/MiniChatTests.swift`. **Ukuran** M, 4 file.

### T08 — Finalisasi adapter WebSocket internal

Isolasi hasil spike di balik kontrak transport injectable. Gunakan ulang server dan kode transport yang terbukti pada M1.

- [x] Factory membuat socket baru per attempt. Adapter memetakan handshake, teks, binary/invalid, error dan close ke event internal. Saran reconnect vendor tetap melewati kebijakan manager (`NET-01`, `ARC-01–02`).
- [x] Pertahankan TLS trust default, I/O asynchronous, dan log tanpa isi pesan atau credentials. SDK tidak mengubah ATS host.
- [x] Verifikasi build consumer dan smoke real handshake/write/echo/close pada server T04. Periksa default trust dengan review adapter serta cek kegagalan sertifikat tak tepercaya pada endpoint uji terkontrol bila diperlukan untuk bukti.

- [ ] Aktifkan adapter di manifest reguler setelah gate iOS 12 pada T05 lulus. Checkout spike mengaktifkan kandidat untuk verifikasi.

**Dependensi** T05, T06. **File** `Networking/WebSocketTransport.swift`, `Networking/StarscreamTransport.swift` atau adapter dependency yang lulus gate. **Ukuran** S, 2 file.

### T09 — Kelola handshake satu sesi

Tambahkan state awal serta deadline connect dan test seams untuk menguji koneksi tanpa server.

- [x] `ConnectionManager` mengelola `idle → connecting → connected` pada konteks serial. Hanya satu socket aktif. Deadline 10 detik terdaftar sebelum `connect`; handshake valid membatalkannya (`NET-01`, `NET-04`).
- [x] Callback transport memeriksa generation dan expected state. Stop menginvalidasi timer/generation sebelum menutup socket. Fake scheduler dapat memicu callback batal, dan mock transport merekam connect/send/close serta callback reentrant (`NET-05`, `ARC-02–03`).
- [x] Verifikasi build dan XCTest untuk handshake terlambat, timeout connect, duplicate handshake dan stop. Tegaskan transisi state serta jumlah side effect transport; UT-03 lengkap pada T10.

**Dependensi** T08. **File** `Networking/ConnectionManager.swift`, `Networking/Scheduler.swift`, `ConnectionManagerTests.swift`, `TestDoubles/FakeScheduler.swift`, `TestDoubles/MockTransport.swift`. **Ukuran** M, 5 file.

### Checkpoint 3 — Koneksi awal

- [x] UT-11 dan tes handshake/deadline lulus. Build consumer bersih dan WebSocket nyata masih echo.
- [x] Review batas public API, default TLS, dan ownership socket sebelum melanjutkan.

## Fase 4 · Pengiriman FIFO

### T10 — Batasi reconnect otomatis

Lengkapi state machine koneksi dari failure aktif hingga reconnect atau exhaustion dengan virtual time.

- [x] Hanya satu retry terjadwal; jalankan setelah 1/2/4/8/16 detik, hitung saat attempt mulai, dan masuk failed setelah lima retry tanpa recovery. `error` + `closed` generasi sama dihitung sekali (`NET-02`, `NET-05`).
- [x] Reconnect timer memeriksa token, expected state dan attempt/epoch. Handshake menghasilkan `connected` tanpa reset counter. Event yang stale atau di state salah tidak memicu koneksi paralel.
- [x] Verifikasi build dan UT-01/03: seluruh penundaan, transisi, jumlah attempt, dan tiadanya timer sesudah failed.

**Dependensi** T09. **File** `Networking/ConnectionManager.swift`, `Models/ConnectionState.swift`, `ConnectionManagerTests.swift`. **Ukuran** M, 3 file.

### T11 — Enqueue input yang valid

Tambahkan store kanonis per sesi dan kontrak envelope `{id,text}` untuk pengiriman teks.

- [x] Validasi blank, 2.000 Swift Characters, 16 KiB UTF-8, encoding/frame keluar 64 KiB dan cap 100 pending termasuk in-flight/failed. Input yang ditolak mempertahankan isi dan urutan antrean (`QUE-05`).
- [x] Simpan teks valid apa adanya. Setiap send yang disengaja punya UUID sendiri. Batas frame masuk diperiksa sebelum decode.
- [x] Verifikasi build dan tes store/codec untuk nilai batas, emoji dan Unicode, queue penuh, serta teks identik yang disengaja. Bagian draft/rapid tap UT-10 dirampungkan pada T17.

**Dependensi** T06. **File** `Models/ChatMessage.swift`, `Models/EchoEnvelope.swift`, `Storage/MessageStore.swift`, `MessageStoreTests.swift`. **Ukuran** M, 4 file.

### T12 — Drain head FIFO melalui matching echo

Hubungkan store dan manager supaya pengiriman online maupun offline masuk antrean sebelum transport write.

- [x] A/B/C offline tidak menulis ke socket. Sesudah handshake, manager hanya mengirim satu head. Echo dengan UUID dan teks cocok pada generation aktif menandai sent, melepas head, dan menambahkan satu incoming record dengan UUID UI tersendiri yang berkorelasi ke outgoing sebelum drain berikutnya (`QUE-01–02`).
- [x] Abaikan duplicate dan stale echo. Malformed, binary, oversized, foreign ID atau teks tidak cocok tidak mengubah head atau menambah bubble. Laporkan invalid frame secara nonfatal bila berguna (`QUE-03`).
- [x] Verifikasi build, UT-02 dan UT-09 dengan A/B/C, event invalid/current/stale, echo duplikat, dan satu snapshot konsisten per perubahan store.

**Dependensi** T10, T11. **File** `Networking/ConnectionManager.swift`, `Storage/MessageStore.swift`, `ConnectionManagerDeliveryTests.swift`, `ConnectionManagerTests.swift`, `TestDoubles/MockTransport.swift`. **Ukuran** M, 5 file.

### Checkpoint 4 — Pengiriman FIFO

- [x] UT-01–03 lulus, dengan core tests bebas jaringan. Invalid frame dan duplicate echo tidak mengubah queue.
- [x] Build consumer lulus. Review store kanonis, drain owner, dan single in-flight sebelum pengerjaan timeout/recovery.

## Fase 5 · Pemulihan pengiriman

### T13 — Pulihkan head saat ACK timeout

Tambahkan deadline echo 10 detik yang mencakup write macet dan pertahankan identitas head saat koneksi gagal.

- [x] Set in-flight dan token deadline sebelum handoff write. Callback ACK timer memeriksa token, generation, expected state dan ID; echo boleh tiba sebelum completion dan mengonfirmasi sekali (`NET-04–05`).
- [x] Disconnect, write failure atau deadline mengembalikan head ke queued dengan UUID lama dan memicu satu recovery. Write completion, echo terlambat dan timer yang dibatalkan tidak mengonfirmasi atau memindahkan head (`QUE-03`).
- [x] Verifikasi build dan UT-04/08 dengan synchronous/reentrant echo, hung write, missing echo, timeout, early echo dan late completion/ACK. Cek head lama dikirim kembali lebih dahulu.

**Dependensi** T12. **File** `Networking/ConnectionManager.swift`, `Networking/WebSocketTransport.swift`, `Networking/StarscreamTransport.swift`, `ConnectionManagerDeliveryTests.swift`, `TestDoubles/MockTransport.swift`. **Ukuran** M, 5 file.

### T14 — Pulihkan queue setelah retry habis

Sambungkan exhaustion dan manual Retry ke delivery status tanpa mengubah ID dan urutan.

- [x] Exhaustion menandai semua pending failed. Send valid berikutnya masuk failed jika ada slot. Send dalam failed tidak mengatur ulang budget atau memulai socket (`QUE-04`).
- [x] Manual Retry dari failed mengembalikan pending ke queued dalam urutan semula, mengatur counter ke nol dan memulai satu attempt langsung. Retry ganda saat connecting/reconnecting/connected diabaikan (`NET-03`, `NET-05`).
- [x] Verifikasi build, UT-06 dan bagian duplicate Retry UT-07. Amati status queue dan jumlah socket sebelum serta sesudah Retry.

**Dependensi** T13. **File** `Networking/ConnectionManager.swift`, `Storage/MessageStore.swift`, `ConnectionManagerManualRetryTests.swift`, `MessageStoreTests.swift`. **Ukuran** M, 4 file.

### T15 — Buktikan kesehatan generation

Gunakan matching echo atau idle stabil untuk memulihkan budget dan memberi health proof pada generation yang sedang aktif.

- [x] Matching echo langsung reset counter dan membuktikan health. Jika connected dengan queue dan in-flight kosong, idle penuh 10 detik dapat melakukan hal yang sama. Handshake saja tidak mengubah keduanya (`NET-03`).
- [x] Enqueue atau drain menginvalidasi stability window sebelum efek transport; saat kembali idle, mulai timer 10 detik baru. Timer lama pada generation yang sama, duplicate handshake, disconnect, dan replacement tidak dapat mengubah state/timer aktif (`NET-05`).
- [x] Verifikasi build dan UT-05/07 dengan fake scheduler yang memicu timer lama saat timer pengganti aktif, serta skenario immediate flapping dan no-echo hingga exhausted.

**Dependensi** T14. **File** `Networking/ConnectionManager.swift`, `Storage/MessageStore.swift`, `ConnectionManagerRecoveryTests.swift`, `ConnectionManagerTests.swift`. **Ukuran** M, 4 file.

### Checkpoint 5 — Pemulihan pengiriman

- [x] UT-04/05/06/08 dan kasus duplicate Retry/handshake UT-07 lulus. Loop no-echo berhenti setelah budget habis.
- [x] Build consumer lulus. Review invalidasi token sebelum cancel, generation sebelum close, dan satu owner untuk drain.

## Fase 6 · Sesi dan tampilan pesan

### T16 — Pertahankan budget saat suspend/resume

Implementasikan kebijakan lifecycle di manager sebelum menghubungkannya dengan notifikasi aplikasi dan navigasi UIKit.

- [x] Saat suspend, simpan alasan dan proof sebelum invalidasi transport/timer, pertahankan counter dan requeue head. Foreground mengonsumsi alasan sekali. Generation proven healthy mendapat satu attempt langsung tanpa reset; successor mulai unproven (`NET-06`).
- [x] Generation unproven atau connecting memakai retry berikutnya. Backoff yang belum mulai dijadwalkan ulang dengan delay penuh dan nomor yang sama. Failed tetap failed; fresh atau terminated tidak mulai akibat foreground. Notifikasi duplikat atau tak berurutan menjaga budget dan satu socket.
- [x] Verifikasi build, UT-12 dan bagian stop/nonterminal UT-07. Simulasikan retry #5 terputus saat connecting maupun sesudah handshake sebelum proof; queue/ID tetap, status failed, tanpa socket keenam. Uji healthy resume lalu suspend lagi sebelum successor mendapat proof.

**Dependensi** T15. **File** `Networking/ConnectionManager.swift`, `ConnectionManagerLifecycleTests.swift`. **Ukuran** S, 2 file.

### T17 — Terbitkan snapshot ViewModel

Hubungkan draft dan intents ke store dan manager. Siapkan snapshot immutable untuk dipakai layar chat.

- [x] ViewModel adalah owner draft dan alasan penolakan. Draft dibersihkan setelah enqueue sukses; rapid tap mengonsumsi satu draft, teks sama yang diketik ulang menjadi UUID baru (`UI-04`, `QUE-05`).
- [x] Setelah enqueue berhasil, VM meminta manager drain. UI menerima snapshot koheren untuk history, connection, delivery, validation dan nonfatal error; tanpa canonical store kedua (`ARC-01`, `ARC-03`).
- [x] Verifikasi build dan UT-10 untuk rapid tap, penolakan/preservasi draft, enqueue offline/failed dengan kapasitas, dan pengiriman teks identik yang disengaja.

**Dependensi** T07, T14. **File** `Chat/ChatViewModel.swift`, `Chat/ChatSnapshot.swift`, `Storage/MessageStore.swift`, `ChatViewModelTests.swift`. **Ukuran** M, 4 file.

### T18 — Render bubble dari riwayat sesi

Tampilkan `UITableView` dari snapshot, lalu sambungkan controller ke graph yang dibuat facade sehingga host membuka sesi nyata.

- [x] Bubble outgoing kanan dan echo kiri memakai token monokrom PRD; reusable cell self-sizing mendukung emoji, multiline, kata tak terputus dan teks panjang. Status hanya tampil di outgoing dan direset saat reuse (`UI-01–02`).
- [x] Awal kemunculan memulai sesi sekali, daftar yang sudah berisi pesan mulai di bawah, dan SDK memakai navigation chrome milik host (`UI-07`).
- [x] Verifikasi build dan tes terkait. Pada example, render snapshot berisi short/multiline/emoji/long words dan cukup banyak row untuk cek reuse; uji real echo melalui composer mulai T19.

**Dependensi** T16, T17. **File** `Chat/ChatViewController.swift`, `Chat/MessageCell.swift`, `Chat/ChatStyle.swift`, `MiniChat.swift`. **Ukuran** M, 4 file implementasi, dengan tes presentasi dan sesi.

### Checkpoint 6 — Sesi dan tampilan pesan

- [x] UT-10 dan UT-12 lulus; build consumer lulus; arah/tinggi bubble dan reuse telah diperiksa.
- [x] Review graph per controller dan snapshot sebelum pengerjaan composer serta scroll.

## Fase 7 · Alur chat lengkap

### T19 — Kirim pesan melalui composer

Tambahkan composer pill dan ikat aksi Send ke draft ViewModel sehingga example bisa mendemokan round-trip WebSocket.

- [x] Placeholder, teks multiline/internal scroll, dan Send berfungsi. Draft invalid atau queue penuh menampilkan alasan inline dan mempertahankan draft. Send valid tetap bisa enqueue ketika offline/failed selama ada slot (`UI-04`, `UI-07`).
- [x] Bubble keluar yang baru dimasukkan ke antrean membawa tampilan ke bawah. Matching echo menambah bubble kiri. Composer tetap tersedia pada seluruh state.
- [x] Verifikasi build dan UT-10 lulus. Consumer dengan Starscream kandidat mendemokan MT-02/07 untuk round-trip, rapid tap, offline, dan input invalid/overlimit/full.

**Dependensi** T18. **File** `Chat/ChatInputBar.swift`, `Chat/ChatViewController.swift`, `Chat/ChatStyle.swift`. **Ukuran** M, 3 file.

### T20 — Pertahankan posisi baca saat layout berubah

Pakai keyboard notifications lintas versi dan terapkan aturan scroll terhadap keyboard, incoming echo dan perubahan status.

- [x] Composer di safe area bergeser sesuai bottom overlap frame keyboard tanpa hitung inset ganda. List mengikuti tinggi composer; keyboard non-overlap tidak mendorongnya. Dukung rotasi, hide, dismiss-on-drag dan lepas observer saat teardown (`UI-03`).
- [x] Ukur posisi sebelum update; incoming/status hanya auto-scroll saat dekat bawah (80 pt baseline). Pertahankan posisi histori saat membaca, termasuk perubahan status dan keyboard. Guard daftar kosong dan scroll setelah layout (`UI-05`).
- [x] Build dan MT-03/04 lulus di simulator untuk kondisi kosong, bawah dan histori, portrait/landscape, dismiss-on-drag, serta keyboard floating di iPad. Tidak ada warning constraint. Keyboard fisik belum diuji.

**Dependensi** T19. **File** `Chat/ChatViewController.swift`, `Chat/ChatInputBar.swift` bila perlu. **Ukuran** S, hingga 2 file.

### T21 — Tampilkan state koneksi dan Retry

Render strip status, empty state, dan nonfatal feedback dari snapshot sesi yang sesungguhnya.

- [x] Tampilkan Connecting dengan spinner, Connected/empty, bubbles, Reconnecting `(n/5)`, dan Connection lost dengan Retry. Status tidak memblokir composer atau mengganti histori. Inline invalid-frame ringkas dan tidak spam (`UI-06–07`).
- [x] Retry hanya aktif pada failed, tidak dapat ditap berulang saat pemulihan, dan melanjutkan antrean lama (`EX-03`, `QUE-04`).
- [x] Build dan UT-06/07 lulus. MT-01/05/06 diuji melalui example dengan Starscream kandidat. Pesan A/B/C terkirim FIFO setelah pemulihan otomatis dan setelah lima percobaan habis lalu Retry manual.

**Dependensi** T19, T14. **File** `Chat/ChatViewController.swift`, `Chat/ChatViewModel.swift`, `Chat/ChatStyle.swift`. **Ukuran** M, 3 file.

### Checkpoint 7 — Alur chat lengkap

- [ ] Clean simulator build. MT-01–07 menggambarkan happy path, keyboard/scroll, recovery otomatis, manual Retry dan invalid input, dengan hasil aktual.
- [ ] Review example sebagai consumer package dan status dari sesi nyata.

## Fase 8 · Kesiapan perangkat

### T22 — Verifikasi aksesibilitas dan appearance

Lengkapi aksesibilitas dan tampilan adaptif dengan token yang sama pada semua komponen chat.

- [x] Dynamic Type menyesuaikan ukuran bubble dan composer. Struktur aksesibilitas mengekspos arah, isi dan status pesan, serta label input, Send, Retry dan koneksi. Target Send dan Retry minimal 44×44 pt (`UI-08`).
- [x] Warna light/dark pada iOS 13+ dan fallback light pada iOS 12 tersedia di kode. Border diperbarui saat trait berubah. Kontras teks normal lulus ambang 4,5:1 (`UI-09`).
- [ ] Selesaikan verifikasi perangkat untuk MT-09 dengan VoiceOver aktif dan runtime iOS 12. Build reguler, pemeriksaan struktur aksesibilitas, serta skenario light/dark dan Dynamic Type terbesar sudah diuji di simulator compact/larger, portrait dan landscape. Toolchain lokal menolak target iOS 12.

**Dependensi** T19, T20, T21. **File** `Chat/ChatStyle.swift`, `Chat/MessageCell.swift`, `Chat/ChatInputBar.swift`, `Chat/ChatViewController.swift`. **Ukuran** M, 4 file.

### T23 — Kaitkan teardown dan lifecycle ke UIKit

Hubungkan manager dengan lifecycle app dan pastikan sesi selesai hanya pada penutupan controller yang telah terjadi.

- [x] Background/foreground memanggil suspend/resume satu kali untuk sesi aktif. Pop/dismiss yang selesai menghentikan manager, melepas observer/callback dan menutup socket. Deinit menjadi fallback (`NET-06`, `ARC-03`).
- [x] Overlay dan interactive pop yang dibatalkan mempertahankan histori, queue dan sesi asli. Membuka kembali chat setelah pop permanen membuat sesi baru yang independen.
- [x] Build dan UT-07/12 lulus. MT-08 lulus melalui example dengan Starscream kandidat. Gesture yang dibatalkan mempertahankan satu socket, pop saat reconnecting menghentikan retry, dan foreground mengirim ulang pesan pending dengan ID yang sama.

**Dependensi** T16, T18, T20, T21. **File** `Chat/ChatViewController.swift`, `Networking/ConnectionManager.swift` bila perlu, `ConnectionManagerLifecycleTests.swift`. **Ukuran** M, hingga 3 file.

### Checkpoint 8 — Kesiapan perangkat

- [ ] MT-08/09, test suite simulator, format check dan strict lint lulus; status runtime iOS 12 siap dilaporkan sesuai evidence.
- [ ] Review cleanup observer, weak callback, dan independent session.

## Fase 9 · Serah terima

### T24 — Tulis panduan reviewer dari bukti aktual

Buat README reviewer-first dalam bahasa Inggris. Satukan bukti P0 yang telah diperoleh dan jalur demo 3–5 menit.

- [x] Quick start berisi tool/version aktual, `npm ci`/`npm start`, project/scheme/destination, endpoint dan hasil yang diharapkan, dua metode publik beserta error handling, serta cara mendemokan recovery/FIFO/Retry (`DOC-01`).
- [x] Catat MVVM, kompatibilitas/dependency pin, semantics echo, budget/reset dan health proof, in-memory queue, risiko server duplicate/half-open, frame cap yang tersedia di adapter, keterbatasan lifecycle dan perbaikan terurut (`DOC-02`).
- [x] Verifikasi panduan terhadap 46 XCTest, hasil lint/format, bukti MT-01–09 dan hasil replay command. README membedakan build/link iOS 12 yang terblokir, runtime iOS 12 yang belum diuji, dan verifikasi clean clone pada T25.

**Dependensi** T22, T23. **File** `README.md`. **Ukuran** XS, 1 file.

### T25 — Ulangi verifikasi dari clean clone

Jalankan persis jalur reviewer dari clone terpisah dan catat bukti versi akhir sebelum menandai P0 siap.

- [ ] MT-10 parsial. Clean clone publik, resolve Starscream, build simulator, 46 XCTest, format/lint, dan demo WebSocket FIFO otomatis serta Retry manual lulus. Build/link iOS 12 masih terblokir (`PKG-03`). Toolchain, command, scheme, destination, dan hasil dicatat di README.
- [x] Perangkat iOS 12 tidak tersedia. MT-11 dicatat sebagai `runtime not tested` terpisah dari hasil build/link. Perintah membuka simulator dikoreksi untuk Device Hub dan diuji ulang (`DOC-02`).
- [x] Peta acceptance P0 ditinjau dan gap dicatat. Riwayat Git, working tree clone, file ignore, shared scheme, lockfile, dan akses reviewer publik sudah diperiksa (`GIT-01–02`).

**Dependensi** T24. **File** `README.md` untuk hasil akhir atau koreksi command. **Ukuran** XS, 1 file untuk pencatatan; perbaikan P0 yang ditemukan dikerjakan pada tugas pemiliknya lalu diverifikasi ulang.

### Checkpoint 9 — Siap direview

- [ ] Seluruh acceptance ID P0 punya bukti yang dapat ditelusuri. Tiga XCTest inti dan regresi P0 telah dijalankan, dengan hasil tercatat.
- [ ] Clean clone, demo real echo/offline/recovery, lint/format dan build target iOS 12 lulus. Runtime iOS 12 dilaporkan sesuai hasil aktual.
- [x] README, history, lockfile, dan shared scheme siap dipakai reviewer. Gate yang masih menghalangi submission dicatat di README.
