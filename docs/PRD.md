# Product Requirements Document — MiniChatSDK

> **Version:** 0.3.1 · **Status:** Final implementation baseline (minor corrections); compatibility gate pending  
> **Product:** MiniChatSDK — reusable iOS Swift Package / take-home assessment  
> **Platform:** iOS 12.0+ · UIKit · Swift Package Manager  
> **Approach:** Requirement-driven development · Lightweight MVVM · Ponytail (full)  
> **Design direction:** Clean, ChatGPT mobile-inspired, original MiniChat identity  
> **Source:** PRD 1.0 (`MiniChatSDK_PRD(1).md`), PRD v0.3 (`MiniChatSDK_PRD_v0.3.md`), senior iOS reviews atas v0.2 dan v0.3, dan arahan desain pengguna.

## 1. Product overview

MiniChatSDK menyediakan layar chat UIKit yang dapat dibuka aplikasi host melalui dua public method, mengirim/menerima pesan teks melalui WebSocket, memulihkan koneksi dengan exponential backoff, dan mempertahankan antrean pesan offline selama sesi aktif. Server lokal mengembalikan pesan (echo) untuk membuktikan komunikasi dua arah; bukan percakapan dengan pengguna kedua atau layanan AI.

Produk yang dinilai adalah **SDK**, bukan example app. Example app hanya membuktikan bahwa SDK dapat diintegrasikan oleh developer lain tanpa menyalin source internal. Fokus: correctness, kompatibilitas iOS 12, reliability, readability, dan pengalaman pengguna yang clean. Prinsip: production-minded, bukan production-scale.

### 1.1 Refinement v0.3

Revisi mempertahankan enam deliverable, seluruh scope dan design tokens v0.2. Perubahan: stability window P0; aturan lifecycle dan retry deterministik; diagram selaras; owner queue drain eksplisit; regression dan manual keyboard/scroll lebih spesifik; `.gitignore` pada M0; caveat exact pin; dan README reviewer-first. Tidak ada build atau test yang diklaim pada tahap dokumen.

### 1.2 Changes from previous PRD (v0.3 baseline)

| Area | Revisi v0.3 |
|---|---|
| Compatibility | Package dan minimal example consumer dibuat pada compatibility spike sebelum feature development |
| Reconnect | Satu recovery counter, reset conditions eksplisit, timeout dimulai sebelum handoff write, bukan setelah completion |
| Offline queue | Satu status `failed` ketika retry exhausted; queue tetap FIFO; tidak ada state paused tambahan untuk pesan |
| Scope | Growing composer, timestamp, advanced lifecycle recovery, heartbeat dan persistence menjadi opsional; basic lifecycle safety tetap wajib |
| UI | Desain monokrom terinspirasi ChatGPT mobile, dengan dua bubble yang benar-benar berbeda arah, adaptive colors dan composer pill |
| Testing | Tiga unit test inti eksplisit: backoff, FIFO, connection state transitions; regression test fokus pada failure path penting |
| Git | Minimal consumer dan compatibility spike ditempatkan di awal, test ditambahkan bersama fitur |
| Documentation | Quick start reviewer-first, asumsi dan keterbatasan dapat diverifikasi |

### 1.3 Minor corrections v0.3.1

Patch atas review v0.3, tanpa perubahan pada enam deliverable, public API, arsitektur, design tokens, atau prioritas fitur. Perbaikan: (1) lifecycle resume hanya memperoleh free attempt jika generation sebelumnya telah terbukti sehat; (2) validasi expected state dan token unik untuk setiap timer; (3) sinkronisasi regression tests dan manual interactive-pop verification; (4) konsistensi versi, operational defaults, dan folder tree. Compatibility gate M0–M1 tetap pending; patch dokumen ini bukan bukti implementasi atau pengujian SDK.

## 2. Deliverables and acceptance map

**P0:** wajib sebelum submission (mencakup ketentuan engineering tambahan pengguna). **P1:** boleh dikerjakan hanya setelah P0 lulus. **P2:** future improvements, tidak diimplementasikan dalam MVP. Angka batas, style tokens, dan keputusan arsitektur berikut adalah baseline desain usulan, bukan ketentuan eksplisit perusahaan.

| ID | Deliverable asli perusahaan | Acceptance IDs | Evidence |
|---|---|---|---|
| D1 | Repo Git dengan commit history wajar | GIT-01–02 | `git log --oneline`, status repository |
| D2 | `Package.swift` `.iOS(.v12)` dan minimal public API | PKG-01–03, API-01–03 | Manifest, actual build, example integration |
| D3 | UIKit: bubble kiri-kanan, dynamic height, keyboard-aware input bar | UI-01–07 | Manual demo / screenshot bukti |
| D4 | Automatic reconnect dengan backoff dan offline queue | NET-01–06, QUE-01–05 | Mock tests + local server demo |
| D5 | Minimal 3 unit test logic non-UI | TST-01–03 | XCTest results |
| D6 | README: cara menjalankan, design decisions, improvements | DOC-01–02 | README + clean clone |
| D7 | Example app dan public/local echo server (ketentuan awal) | EX-01–03 | Build dan real network demo |
| E1 | Requirement-driven development, MVVM, DI, error handling | ARC-01–03, NET/QUE/API criteria | Code review + regression tests |
| E2 | UI states, auto-scroll, Dynamic Type, dark mode, accessibility | UI-04–09 | Manual acceptance matrix |
| E3 | Ponytail, SwiftLint dan SwiftFormat | QLT-01–03 | Skill invocation, configs, lint results |

Seluruh acceptance IDs didefinisikan di bagian terkait. Tidak ada status passed sebelum evidence aktual. P0 gagal berarti submission belum siap; gap runtime iOS 12 tanpa perangkat harus dicatat terpisah dari hasil compile.

## 3. Product scope and user stories

### 3.1 Scope

| P0 — MVP | P1 — Optional | P2 / Out of scope |
|---|---|---|
| SDK iOS 12 dan dua public methods | Persistent outbox | Auth, multi-user routing, multi-room |
| Programmatic UIKit chat, self-sizing bubbles | Growing composer / timestamp | Attachment, voice, video, typing, read receipts |
| Offline queue, visible status, FIFO | Heartbeat / reachability hints | Production idempotency, durable server ACK |
| Bounded reconnect, timeout, cancellation | Advanced lifecycle recovery | Push, background socket permanen |
| Light/dark (iOS 13+), accessibility, safe area | CI, screenshots, demo GIF | Theme framework, pagination, localization |
| XCTest, local echo, example, quality tooling, README, Git history; stability window | Retry jitter | Reimplementasi WebSocket protocol dari nol |

### 3.2 User stories

- **US-01 — Integrator:** menambahkan SPM, mengatur URL, membuat UIViewController, tanpa mengetahui vendor transport.
- **US-02 — User:** mengirim pesan dan melihat outgoing bubble di kanan serta echo incoming di kiri; teks panjang tetap terbaca.
- **US-03 — User:** mengirim ketika offline, mengetahui status queued, dan melihat pengiriman berlanjut otomatis secara FIFO ketika server kembali.
- **US-04 — User:** memahami ketika retry habis, menggunakan Retry tanpa kehilangan pesan sesi aktif.
- **US-05 — Reviewer:** menjalankan demo, menguji kegagalan/recovery dan membaca trade-off tanpa layanan internet publik.

### 3.3 Main flows

**Happy path:** host configure → factory → tampilkan chat → handshake sukses → empty → user Send → outgoing queued/sending → matching echo → outgoing sent + satu incoming bubble → scroll jika sesuai.

**Offline:** socket gagal → backoff → user enqueue A/B/C → reconnect → send A → echo A → send B → echo B → send C → echo C. Jika putus saat B, B tetap head dengan UUID lama. Jika retry habis, pending menjadi failed dan dipertahankan untuk Retry manual.

## 4. Technical baseline and compatibility gate

| Component | Baseline |
|---|---|
| Language | Swift 5 language mode, Swift tools 5.9 (referensi) |
| Toolchain | Xcode 15.4 / Swift 5.10 sebagai referensi, bukan hasil build aktual |
| UI | UIKit programmatic, Auto Layout, UITableView |
| WebSocket | Satu library iOS 12-compatible; Starscream 4.0.8 kandidat pertama, belum lulus gate |
| State / async | Closure/delegate, main queue untuk mutasi state, asynchronous socket I/O |
| Architecture | Lightweight MVVM + initializer injection |
| Storage | In-memory per chat controller/session |
| Server | Local Node.js + `ws`, lockfile |
| Tests | XCTest, fake scheduler dan mock transport |
| Quality | Ponytail full, SwiftLint, Nick Lockwood SwiftFormat |
| UI language | English |

### 4.1 Mandatory compatibility spike (M0–M1)

1. Catat `sw_vers`, `xcodebuild -version`, `swift --version` dan runtime simulator yang tersedia. Xcode 15.4 secara resmi memiliki deployment range iOS 12–17.5 pada macOS Sonoma 14.x; simulator yang tercantum iOS 15–17.5. Xcode baru dapat memiliki minimum deployment yang lebih tinggi. Gunakan environment/toolchain yang benar-benar mendukung iOS 12, bukan hanya override setting.
2. Buat package dengan product `MiniChatSDK` dan `.iOS(.v12)`, plus consumer UIKit minimal dengan deployment target 12 dan relative local SPM reference. Build/link package melalui consumer sebelum feature development.
3. Verifikasi manifest Starscream pada tag kandidat, dependency transitif, license, Swift tools version, kode API availability (termasuk engine yang dipilih pada iOS 12) dan actual resolve/build. Pin versi yang terbukti compatible. Jika gagal, pilih satu alternatif kompatibel, catat alasan; jangan menaikkan minimum iOS.
4. Jalankan spike koneksi sesungguhnya (handshake, write, echo, disconnect) pada simulator/device tersedia. Jangan mengganti transport menjadi HTTP atau mock untuk menyatakan gate lulus. Jika spike code sementara tidak diperlukan, hapus setelah verifikasi, jangan meninggalkan API publik ekstra.
5. Build dengan deployment target iOS 12 menggunakan toolchain yang mendukung. Uji runtime perangkat iOS 12 jika tersedia; jika tidak, tulis “iOS 12 compile verified; runtime not tested” hanya bila compile benar-benar lulus. Simulator baru bukan bukti runtime iOS 12.
6. Jika host macOS tidak bisa menjalankan toolchain yang mendukung target, catat blocker dan gunakan environment alternatif yang sah. Jangan menyatakan compatible hanya karena manifest menerima `.v12` atau build simulator modern berhasil.

### 4.2 Availability constraints

- `URLSessionWebSocketTask`, Combine, SwiftUI, SF Symbols, diffable data source dan dynamic system colors tertentu memerlukan iOS 13+. Jangan gunakan tanpa fallback; native WebSocket iOS 13 tidak boleh menjadi satu-satunya transport.
- `UIKeyboardLayoutGuide` memerlukan iOS 15. Gunakan keyboard notifications pada seluruh target agar satu code path cukup.
- Gunakan `safeAreaLayoutGuide`, UIKit fonts, `UIBezierPath`/Core Graphics atau simple text/icon untuk tombol; adaptive colors melalui `if #available(iOS 13.0, *)` dengan light fallback.
- AppDelegate lifecycle yang compatible dengan iOS 12; SceneDelegate tidak diperlukan untuk demo sederhana.
- SwiftLint dan SwiftFormat adalah tooling development, bukan dependency runtime atau syarat consumer build.

### 4.3 Operational defaults (internal only)

| Setting | Value |
|---|---|
| Initial connection timeout | 10 seconds per attempt |
| Echo acknowledgement timeout | 10 seconds sejak send dimulai, mencakup write yang macet |
| Automatic reconnect | 5 attempts per recovery cycle, di luar initial attempt |
| Backoff | 1, 2, 4, 8, 16 seconds |
| Idle connection stability window | 10 seconds continuously connected and idle (no pending/in-flight messages) |
| In-flight messages | 1 |
| Message limit | 2,000 Swift Characters dan 16 KiB UTF-8 text |
| Encoded text frame limit | 64 KiB; validasi setelah encoding; server maxPayload setara |
| Pending queue cap | 100 termasuk in-flight dan failed |
| Demo URL | `ws://127.0.0.1:8080` (verifikasi di simulator) |

Tidak perlu menjadikan parameter tersebut public API. Batas adalah keputusan desain untuk membuat behavior terukur. Batasi frame client sebelum decode; pembatasan alokasi sebelum menerima frame tergantung library dan harus didokumentasikan jika tidak tersedia.

## 5. Swift Package and public API

Manifest template berikut menggunakan kandidat dependency; finalize hanya setelah gate lulus.

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MiniChatSDK",
    platforms: [.iOS(.v12)],
    products: [
        .library(name: "MiniChatSDK", targets: ["MiniChatSDK"])
    ],
    dependencies: [
        .package(url: "https://github.com/daltoniam/Starscream.git", exact: "4.0.8")
    ],
    targets: [
        .target(name: "MiniChatSDK", dependencies: ["Starscream"]),
        .testTarget(name: "MiniChatSDKTests", dependencies: ["MiniChatSDK"])
    ]
)
```

**Exact pin trade-off:** `exact: "4.0.8"` hanya dipertahankan untuk assessment jika kandidat lolos gate. Pin exact memudahkan reproducibility, tetapi dapat menyebabkan konflik resolusi bila host menggunakan versi Starscream lain. Catat keterbatasan ini di README; untuk SDK produksi evaluasi version range yang kompatibel, tanpa mengklaim kompatibilitas sebelum diuji.

Public contract (signature ilustratif, bukan implementasi siap compile):

```swift
public enum MiniChat {
    public static func configure(url: URL) throws
    public static func makeChatViewController() throws -> UIViewController
}
```

Host example:

```swift
import MiniChatSDK
import UIKit

func openChat(url: URL, from navigationController: UINavigationController) throws {
    try MiniChat.configure(url: url)
    let chat = try MiniChat.makeChatViewController()
    navigationController.pushViewController(chat, animated: true)
}
```

Host menangani error dengan alert yang recoverable. `configure` hanya memvalidasi URL dan menyimpan konfigurasi; tidak membuka socket. API main-thread only dan didokumentasikan. URL absolute, scheme `ws`/`wss`, host tidak kosong; tolak fragment, embedded credentials, port invalid bila dapat dideteksi, URL invalid; konfigurasi gagal tidak menghapus konfigurasi valid sebelumnya. SDK menerima kedua scheme, rekomendasikan `wss` non-lokal dan `ws` untuk demo lokal. Jangan bypass TLS atau mengubah ATS host. Factory tanpa configure harus throw. Factory mengambil URL snapshot dan membuat graph baru; reconfigure tidak mengubah sesi existing. Semua komponen lain `internal`, termasuk error detail bila tidak dibutuhkan public branching. Tidak ada global socket, public send/connect/theme atau public retry config.

**Acceptance criteria:**

- [ ] **PKG-01:** root manifest, product/module dan platform tepat `.iOS(.v12)`.
- [ ] **PKG-02:** example mengimpor library via SPM tanpa salinan source.
- [ ] **PKG-03:** dependency graph dan build iOS 12 diverifikasi; toolchain dan runtime evidence dilaporkan terpisah.
- [ ] **API-01:** URL valid → configure/factory berhasil; VC dapat di-push atau dipresentasikan.
- [ ] **API-02:** invalid/unconfigured → recoverable error, tanpa network attempt/crash; konfigurasi valid lama tetap.
- [ ] **API-03:** reconfigure hanya memengaruhi factory berikutnya; integrator tidak perlu import vendor/tipe internal.

## 6. UI/UX — ChatGPT mobile-inspired design system

### 6.1 Visual direction

Ambil karakter visual ChatGPT mobile sebagai inspirasi, bukan pixel-perfect clone: background netral, typography native, ruang kosong yang nyaman, visual hierarchy sederhana, outgoing bubble lembut di kanan, incoming bubble subtle di kiri, composer berbentuk pill, ikon minimal. Tidak menggunakan logo ChatGPT/OpenAI, nama merek, aset proprietary atau mengimplementasikan fitur AI. Nama layar tetap **MiniChat**. Jangan menambahkan hamburger menu, model picker, attachment, voice, avatar, atau ikon ellipsis yang tidak berfungsi. Setiap control memiliki tindakan nyata.

```text
┌─────────────────────────────────┐
│ ‹          MiniChat             │  Host navigation bar
│          ● Connected            │  Lightweight status strip
│                                 │
│                 ╭─────────────╮ │
│                 │ Hello there │ │  Outgoing · right
│                 ╰─────────────╯ │
│                            Sent │
│ ╭─────────────╮                 │
│ │ Hello there │                 │  Incoming echo · left
│ ╰─────────────╯                 │
│                                 │
│                                 │
│ ╭─────────────────────────────╮ │
│ │ Message…                ↑   │ │  Pill composer
│ ╰─────────────────────────────╯ │
│             ━━━━━━━             │  System safe area
└─────────────────────────────────┘
```

Wireframe konseptual, bukan snapshot device. Incoming tetap sebuah bubble dengan surface/outline sangat ringan; jangan membuatnya plain text seluruhnya karena brief meminta bubble kiri-kanan. Tidak ada fixed-height message cells. Host bertanggung jawab atas navigation chrome/dismiss jika modal; SDK tidak membuat navigation bar kedua.

### 6.2 Color tokens

| Semantic token | Light / iOS 12 fallback | Dark (iOS 13+) | Usage |
|---|---|---|---|
| canvas | `#FFFFFF` | `#171717` | Screen and list |
| outgoingSurface | `#F0F0F0` | `#303030` | Right bubble |
| incomingSurface | `#FAFAFA` | `#202020` | Left bubble |
| incomingBorder | `#E7E7E7` | `#383838` | 1 pt subtle outline |
| textPrimary | `#171717` | `#F5F5F5` | Message and heading |
| textSecondary | `#666666` | `#B0B0B0` | Delivery and connection labels |
| composerSurface | `#FFFFFF` | `#212121` | Input container |
| composerBorder | `#DADADA` | `#494949` | Input outline |
| placeholder | `#707070` | `#A3A3A3` | Placeholder |
| actionFill | `#171717` | `#FFFFFF` | Send button |
| actionGlyph | `#FFFFFF` | `#171717` | Send arrow |
| disabledFill | `#E8E8E8` | `#414141` | Disabled send |
| disabledGlyph | `#858585` | `#969696` | Disabled glyph |
| successText | `#166534` | `#86EFAC` | Connected status only |
| warningText | `#92400E` | `#FCD34D` | Reconnecting / queued optional |
| errorText | `#B91C1C` | `#FCA5A5` | Error / failed |

Use a small internal token namespace (e.g. `ChatStyle`); no theme engine. Use dynamic `UIColor` with availability guard, and refresh resolved layer `CGColor` borders on trait changes. iOS 12 uses light only. Normal text target contrast ≥4.5:1 against its actual surface; check active icons/touch boundaries for legibility, disabled controls need not pretend to be active. State conveys text and not color alone. Avoid gradients, heavy shadows, decorative accent colors, blur or transparent overlay that reduces readability.

### 6.3 Typography, layout and component rules

| Token | Proposed baseline (pt) |
|---|---|
| Title | System 17 semibold / headline |
| Message + composer | System 17 / body, multiline and Dynamic Type |
| State / delivery label | System 12–13 / caption, Dynamic Type |
| Spacing | 4 / 8 / 12 / 16 / 24 / 32 |
| Horizontal screen insets | 16 (reduce only if needed on compact width) |
| Bubble content padding | 12 horizontal, 8–10 vertical |
| Bubble radius | 20; visually rounded but avoid clipping text |
| Maximum bubble width | 80% of list usable width; may relax at accessibility sizes |
| Message row vertical spacing | 8; outgoing status below bubble with 4 pt spacing |
| Composer corner radius | 24–28; adapt if content expands |
| Composer outer inset | 12–16 horizontal, 8 vertical relative safe area |
| Send control | Circular 36 pt visual glyph/background within ≥44×44 pt hit area |
| Minimum composer height | ~52 pt at default text size; grows as required for accessibility |

Prefer system `preferredFont(forTextStyle:)` over hardcoded size in rendering. Numeric sizes are baseline; accessibility sizes may grow. Send icon is simple up-arrow (SF Symbol guarded on iOS 13+ or one cross-version `UIBezierPath`/text arrow). VoiceOver calls it “Send message”. No extra icon library or assets necessary.

### 6.4 Message list

- `UITableView` ordinary data source, reusable custom cell, `rowHeight = .automaticDimension`, estimated height about 60 pt. Full top-to-bottom constraints dibuat sekali dan digunakan ulang, bukan ditambah pada setiap update; multiline label (`numberOfLines = 0`). Use leading/trailing alignment: in English incoming left, outgoing right. Long text, emoji, newline and long unbroken words wrap; never truncate body.
- Incoming has no delivery status; outgoing shows `Queued`, `Sending…`, `Sent`, or `Failed` beneath bubble. Status concise, small but readable. Reset reuse state (alignment, constraints, content, colors, status, accessibility). Timestamp optional P1.
- Preserve insertion order; never resort by untrusted server timestamp. Append matching echo only once. Render snapshot after a coherent transaction, no duplicated canonical array.
- Initial loaded list scrolls to bottom when nonempty; own new message scrolls to bottom; incoming auto-scroll only if near bottom (80 pt baseline) **measured before content update**. If reading history, preserve visible position, including when an existing status changes. Scroll after layout; guard empty list. No need for custom scroll animation or jump-to-bottom FAB.

### 6.5 Composer and keyboard

- Baseline simple native text input (`UITextView` with placeholder or equivalent), Send button. P0 input remains readable/usable with larger font, line wrapping or internal scroll. Auto-growing from 1 to 4 lines is P1 polish; long text still accepted/rendered; P0 need not implement a growing composer algorithm.
- Send disabled on empty/whitespace-only/invalid draft or full queue; remain enabled offline/failed if valid and queue has capacity. Preserve draft when rejected and give inline reason (also when validation/cap causes disabled state). Clear only after successful enqueue. Rapid taps on one draft consume it once; identical text intentionally retyped is a new message.
- Anchor composer to safe area bottom; handle `keyboardWillChangeFrame`/hide, convert end frame into view space, apply only bottom overlap above safe area and system duration/curve. No double-count of safe area. Hardware/floating keyboard that does not cover bottom must not push composer unnecessarily. Table bottom constrained to composer top. Saat keyboard muncul, tinggi list menyesuaikan ruang yang tersisa; jika sebelumnya di bawah, pesan terakhir tetap terlihat. Jika sedang membaca histori, pertahankan posisi tanpa memaksa scroll. Saat keyboard hilang, pulihkan layout semula tanpa extra bottom inset; kasus list kosong harus aman. Support rotation, keyboard dismissal on drag, remove observers on teardown.
- Composer remains visible on empty, offline, error and connected; status strip and errors must not cover input. Avoid modal alerts for transient connection errors. No dead buttons.

### 6.6 UI states

Connection status and content state are independent; a populated chat can be offline. Do not replace history with a full-screen spinner/error.

| Situation | Status strip | Content | Actions |
|---|---|---|---|
| First connect | Connecting… + small spinner | Empty if no messages | Compose/send to queue, back |
| Connected empty | Connected | Centered “No messages yet” + “Send a message to start.” | Send |
| Connected success | Connected | Bubbles | Send, scroll |
| Backoff / reconnect attempt | Reconnecting (n/5)… | Existing bubbles, queued status | Send to queue, back |
| Exhausted | Connection lost. | Existing bubbles, pending failed | Retry, send to queue if capacity |
| Invalid frame | Brief inline nonfatal error | Existing bubbles remain | Continue; recovery only if deadline/socket fails |
| Invalid draft / full queue | Existing connection state | Inline validation feedback near composer | Edit / wait / Retry if applicable |

Use text label and optional small indicator; no alert loop. Connecting spinner stops promptly when connected, failed or stopped. Retry is one clear button with ≥44 pt touch target, disabled/hidden once tapped. Loading/empty/success/error demonstrate actual state, not hardcoded demo screens.

### 6.7 Accessibility and verification

- Dynamic Type via preferred fonts and `adjustsFontForContentSizeCategory`; no fixed clipping at accessibility sizes. Adaptive light/dark on iOS 13+, explicit light fallback iOS 12. VoiceOver labels for input, Send, Retry, state and bubble direction/content/delivery; avoid duplicate announcements. Preserve safe area portrait/landscape; minimum touch area 44×44 pt.
- Verify contrast in both modes, text wrapping and keyboard behavior on compact iPhone width and larger display. Prefer native behavior; no complex design-system framework.

**Acceptance criteria:**

- [ ] **UI-01:** outgoing right and echo incoming left, both visible bubbles, monokrom styling sesuai tokens.
- [ ] **UI-02:** dynamic height displays single/multiline, emoji, unbroken word, long text; reuse across many rows does not mix alignment/status.
- [ ] **UI-03:** composer rises with keyboard and returns safely; rotation/hide/hardware when available; no overlap or constraint warning.
- [ ] **UI-04:** send validation, rapid taps and rejected draft preserve intended behavior; send works offline.
- [ ] **UI-05:** correct auto-scroll and preserve reading position on incoming/status update.
- [ ] **UI-06:** actual loading, empty, success, reconnecting, failed states demonstrable, history preserved, Retry restores.
- [ ] **UI-07:** no placeholder nonfunctional control, no duplicated navigation bar, no proprietary branding.
- [ ] **UI-08:** Dynamic Type and VoiceOver usable; touch targets ≥44 pt; labels communicate state without relying on color.
- [ ] **UI-09:** readable light/dark appearance on supported runtime, iOS 12 light fallback and safe area maintained.

## 7. Model and echo protocol

| Field | Type / meaning |
|---|---|
| id | UUID, local outgoing identity stable across retries |
| text | String, validated, preserve meaningful whitespace/newlines |
| direction | incoming / outgoing |
| createdAt | Date (optional if not used; no ordering dependency) |
| deliveryStatus | queued / sending / sent / failed; nil for incoming |
| relatedOutgoingID | UUID? on echo incoming for correlation |

Wire envelope JSON text (`Codable`):

```json
{"id":"550e8400-e29b-41d4-a716-446655440000","text":"Hello!"}
```

Server echoes frame verbatim to sender only. Matching active outgoing UUID and text on current connection generation means acknowledgement: mark outgoing sent, remove queue head, append one incoming bubble with distinct UI UUID + correlation, then drain next. Duplicate accepted echo, foreign ID, stale generation, malformed JSON, binary, oversized frame, or mismatched text cannot acknowledge head. Duplicate/stale events are ignored; malformed/foreign/mismatched response is nonfatal and must not cancel ack deadline; surface concise error where useful without spam. Text equality means decoded String equality, not byte-identical JSON serialization. Enforce wire size before decode and before send. Store only one canonical message record per UI identity; use pending IDs if helpful.

**Important semantic boundary:** this is an echo-compatible SDK, not a generic production chat server client. `sent` means matching echo received; transport write completion alone does not prove remote delivery. No delivered/read guarantee. Client suppresses duplicate bubbles, not server-side duplicate processing. Retry can resend a frame already received by server. No exactly-once or guaranteed eventual delivery claim.

## 8. Connection management and retry policy

### 8.1 Transport and state

Internal `WebSocketTransport` contract includes connect, disconnect/cancel, send(text:), and events connected/text/error/closed (binary can be invalid event). Vendor types remain in adapter. Use a simple transport factory for a fresh socket per attempt. Map vendor errors, cancel/close to one failure event; vendor reconnect suggestions do not bypass manager policy. Socket connected only on handshake callback; all I/O asynchronous. One current socket and one reconnect timer max per session; stale callbacks ignored via monotonically advancing generation/token.

| Connection state | Meaning |
|---|---|
| `idle` | Not started or intentionally stopped/suspended |
| `connecting` | Initial or retry handshake in progress |
| `connected` | Handshake completed; queue may drain |
| `reconnecting(attempt: Int)` | Waiting for scheduled retry, one-based |
| `failed` | Retry exhausted, manual action needed |

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> connecting: fresh start / healthy lifecycle resume
    connecting --> connected: handshake success
    connecting --> reconnecting: failure, budget remains
    connected --> reconnecting: unexpected close / ack timeout, budget remains
    reconnecting --> connecting: backoff fires
    connecting --> failed: budget exhausted
    connected --> failed: budget exhausted
    failed --> connecting: manual Retry
    connecting --> idle: intentional stop
    connected --> idle: intentional stop
    reconnecting --> idle: intentional stop
    connecting --> idle: background suspend
    connected --> idle: background suspend
    reconnecting --> idle: background suspend
    idle --> reconnecting: foreground resumes unhealthy / interrupted recovery
    idle --> failed: foreground / budget exhausted
    failed --> idle: end session
```

### 8.2 Single recovery counter (revised)

`retriesUsed` is owned by ConnectionManager. Initial attempt, immediate manual Retry, and the strictly qualified healthy lifecycle resume in Section 8.3 are not automatic retries. On failure of an active generation, cancel connect/ack timers, return in-flight to queued, invalidate/close transport and evaluate budget. If `retriesUsed < 5`, schedule one attempt `n = retriesUsed + 1` at `delay = 2^(n-1)` seconds (1/2/4/8/16). Increment when scheduled retry actually begins, not merely when timer scheduled. If no budget remains, enter failed and mark all pending failed. No sixth automatic attempt in the same recovery cycle.

| Event | Counter rule |
|---|---|
| Start fresh session | Set 0 |
| Automatic retry starts | Increment once |
| Connect failure / timeout / unexpected close / echo timeout | Do not reset; schedule next if budget remains |
| New socket generation | Health proof starts false; do not reset retry budget merely for creating a generation |
| Handshake success | Do not reset; drain head if pending; start idle stability timer only when queue and in-flight are empty |
| Connected continuously idle for 10 seconds, no pending/in-flight throughout | Reset 0; mark this generation proven healthy |
| Matching echo received | Reset 0; mark this generation proven healthy: meaningful delivery progress |
| Manual Retry from failed | Reset 0 and make one immediate attempt; pending failed → queued |
| Manual Retry while connecting/reconnecting/connected | Ignore |
| Intentional end session | Cancel tasks and dispose; no auto-reconnect |

Example: pending A; initial connect success; send A, ack timeout; reconnect at 1s and send A again. If each handshake succeeds but no matching echo, continue 2/4/8/16; after the fifth retry fails/ack times out, enter failed. Counter does not reset merely because a socket opened while A pending. Once A is acknowledged, recovery budget is restored for the next independent failure. Immediate idle flapping does not reset the counter: after the fifth started retry fails before stability, enter failed. The cap applies per recovery cycle, not for the lifetime of a healthy session; jitter remains optional.

**Stability window (P0):** start a cancellable 10-second timer when the current generation is connected, the pending queue is empty and no message is in flight, including immediately after an idle handshake. If a new message is accepted or a send begins, invalidate/cancel the window before draining; when the queue and in-flight slot are empty again, start a fresh full window. At expiry reset only if the callback has the current timer token, the same generation is still connected, and no pending/in-flight message existed throughout the window. A matching echo independently resets the counter immediately. Disconnect, timeout, background, termination or generation replacement invalidates/cancels the timer. Stale callbacks, including a cancelled timer from the same generation, cannot reset the counter. Pending queued items are drained promptly and do not authorize a stability reset.

**Health proof (internal, per generation):** a generation becomes proven healthy only after its first matching echo or successful full stability window. A handshake alone is not proof, even when `retriesUsed == 0`. The proof remains true for that live generation until it is invalidated; a fresh transport generation starts unproven. Capture the proof before invalidating a connected socket on background entry, solely to select the saved suspension reason. Do not copy the proof onto a new generation. This is a boolean or equivalent existing-state marker, not a second retry counter or new public connection state.

### 8.3 Timeouts, cancellation and lifecycle

- Connect deadline starts before initiating transport connect. Ack deadline starts before handing frame to transport after in-flight state established; synchronous/reentrant events safe. Cancel on corresponding success/stop; no duplicate timer. Write completion (if vendor provides it) is not an acknowledgement.
- **Event validity:** before mutating state, validate current socket generation and expected state/event context. Accept handshake only in `connecting` for the current attempt (duplicate `.connected` in `connected` is ignored, without resetting timers, publishing redundant transitions, or draining again). Accept an echo only in `connected` with matching current in-flight/head ID and text. Accept transport failure only from an active connecting/connected generation. Ignore irrelevant or stale events without side effects; delayed write completion cannot acknowledge or change a message no longer in flight.
- **Timer validity:** each scheduling of a connect deadline, ACK deadline, reconnect delay or stability window receives a fresh internal token, even within the same socket generation. A callback must match the currently registered token and expected state; additionally match generation for socket-bound timers, the recovery attempt/epoch for reconnect timers, and in-flight message ID for ACK timers. Invalidate the token before cancellation/replacement or before executing an accepted one-shot callback. Invalidate the old socket generation before disconnecting it. Register the new state/tokens before any action that can synchronously call back. A cancelled callback that executes anyway is a no-op, including when a new timer of the same kind exists on the same generation. Use the existing scheduler and lightweight tokens; no new framework.
- Serialize store/manager/facade mutation on main queue; transport callback hops to this context (avoid unnecessary async hops if already serial). Schedule cancellable work using GCD and inject a small fake scheduler for tests. Snapshot published after consistent state changes; prevent reentrant duplicate drains. No UI thread blocking.
- Unexpected failure returns head to queued, preserves ID/order, cancels work, and closes invalidated socket. Repeated `.error` + `.closed` from one socket or delayed timeout must trigger only one recovery.
- Start once when chat appears; intentional dismissal/pop/session end stops and cancels timers, invalidates generation, detaches callbacks and observers, closes socket. Temporary overlay is not permanent dismissal; handle cancelled interactive pop without disposing active session. Weak callbacks prevent retain cycles; explicit stop is primary cleanup, deinit defensive fallback.
- Basic lifecycle P0: before invalidating a socket on background entry, capture the suspension reason and whether its current generation is proven healthy (Section 8.2). Invalidate/cancel socket, timers and stability window and requeue in-flight head; retain session, queue, counter and saved reason. On foreground of the still-active session:
  - Previously connected, **proven healthy generation:** make exactly one immediate lifecycle connection attempt, without incrementing or resetting the counter; its failure uses the remaining budget. Consume the saved resume reason once. The resulting new generation is unproven until its own matching echo or full stability window succeeds; it cannot inherit another free resume.
  - Previously connected, **unproven generation:** treat suspension as interrupted recovery, not a healthy lifecycle resume. Schedule the next automatic retry using remaining budget and normal backoff; if all 5 retries were started, enter failed, keep pending IDs/order and mark pending failed. Do not create a free immediate attempt, even if the handshake succeeded or the current counter is 0.
  - Connecting (initial, manual, lifecycle or automatic): treat interrupted attempt as failed. A started automatic retry remains counted; use remaining budget to schedule the next retry or enter failed if none remains. No free replacement attempt.
  - Waiting for backoff: reschedule the same unstarted retry using its full original delay; it has not consumed budget. Repeated background/foreground does not increment it.
  - Failed: remain failed until manual Retry. Terminated session: never resume. A session that has not started remains idle until its normal start.
  Foreground never resets budget; a fifth started retry interrupted by background while connecting or after handshake but before health proof becomes failed upon foreground. State `idle` during suspension is distinguished internally from fresh/terminated idle; foreground consumes the saved reason once, not a generic start. Duplicate or out-of-order lifecycle notifications cannot create parallel work or change the saved reason of an already suspended session. No background entitlement or complex Scene handling required.
- Example: retry #5 begins (`retriesUsed = 5`) → handshake succeeds (unproven) → background before matching echo/10-second idle proof → foreground → failed, with no sixth socket. Conversely, a proven healthy generation may resume once immediately, but if that new generation is suspended before its own proof it must use the normal retry path.
- TLS trust default; no custom permissive certificate validation. Accept `ws` for demo and document `wss` recommendation for nonlocal. Use narrowly scoped host demo networking allowances only if needed. Do not log sensitive message bodies or credentials.

**Acceptance criteria:**

- [ ] **NET-01:** real handshake/send/echo/close; connected only on handshake.
- [ ] **NET-02:** failures produce 1/2/4/8/16 delay, exactly 5 retries then failed if no recovery; no parallel socket/timer.
- [ ] **NET-03:** reset rules verified for 10-second idle stability, no reset on handshake or pending/in-flight window, matching echo and manual Retry; health proof is per generation and always-opening/no-echo server cannot retry indefinitely for same head.
- [ ] **NET-04:** connect and ack deadlines cover hung handshake/write/missing echo, preserve head and schedule a single recovery.
- [ ] **NET-05:** duplicate failure/handshake, stale generation, wrong expected state, cancelled or replaced same-generation timer callback and repeated Retry cannot mutate current state or schedule/drain twice.
- [ ] **NET-06:** intentional close/background cancels work, retains pending during temporary suspension; only a proven healthy generation qualifies for one free lifecycle resume, never inherited by its successor; unproven/connecting suspension respects remaining retry budget including exhausted retry #5; permanent close cannot reconnect.

## 9. Offline queue and delivery state

```mermaid
stateDiagram-v2
    [*] --> queued: valid send / manager not failed
    [*] --> failed: valid send / manager failed
    queued --> sending: connected, head only
    sending --> sent: matching echo
    sending --> queued: disconnect / timeout / suspend
    queued --> failed: retry exhausted
    sending --> failed: retry exhausted after invalidation
    failed --> queued: manual Retry
    sent --> [*]
```

New valid input in manager failed state enters pending directly as `failed`; not a new automatic retry. Store queue is FIFO; only head may be sending; maintain one in-flight max. All sends (online/offline) enter queue first. On matching echo, one atomic store update marks sent, removes head and appends incoming; next head drains. Never dequeue at write completion. On failure requeue same head without moving to tail or changing ID. On retry exhaustion mark every pending failed, keep queue order. On manual Retry convert failed to queued and resume. Cap 100 includes failed/in-flight; reject new messages without silently dropping old or clearing draft. Validate input blank/limits and encoded envelope before enqueue. No disk storage; temporary background preserves queue while process alive; permanent close or process termination discards it. README must make this visible.

**Reliability invariants:** at most one current WebSocket; at most one scheduled reconnect; at most one in-flight outgoing message; only queue head can be acknowledged; confirmed message never returns to queued.

Example: `[A,B,C]` → ACK A → `[B,C]` → B times out → `[B,C]` → reconnect sends same UUID B → ACK B → `[C]` → ACK C → `[]`.

**Acceptance criteria:**

- [ ] **QUE-01:** offline A/B/C are accepted visibly as queued; no network writes before connected.
- [ ] **QUE-02:** FIFO and max one in-flight; only matching current-generation echo marks sent and dequeues; one incoming bubble per acknowledged outgoing.
- [ ] **QUE-03:** disconnect mid-send preserves head/UUID; duplicate/stale/invalid echo never mutates unrelated head or adds duplicate bubbles.
- [ ] **QUE-04:** exhausted pending and new pending are failed; manual Retry restores queued in original order; no automatic reset on Send.
- [ ] **QUE-05:** blank, oversized/encoding failure or full queue rejected explicitly, no silent message loss; deliberate identical text gets distinct UUIDs.

## 10. Architecture and state ownership

```mermaid
flowchart TD
    Host[Example / Host] --> Facade[MiniChat public facade]
    Facade --> VC[ChatViewController]
    VC --> VM[ChatViewModel]
    VM --> Store[MessageStore]
    VM --> Manager[ConnectionManager]
    Manager --> Store
    Manager --> Transport[WebSocketTransport]
    Manager --> Scheduler[Retry / deadline scheduler]
    Transport --> Adapter[Concrete WebSocket adapter]
    Adapter <--> Server[Echo server]
```

| Component | Owns / responsibility | Must not |
|---|---|---|
| MiniChat | Config, graph composition, factory | Own active socket/queue |
| ChatViewController | UIKit, keyboard, scroll, render snapshot/user intents | Encode wire protocol, manage retry |
| MessageCell / ChatInputBar | Layout, accessibility, input events | Own business queue/network |
| ChatViewModel | Input draft, validation feedback, UI snapshot, calls store/manager | Duplicate canonical messages, UIKit-dependent business logic |
| MessageStore | Canonical message history, pending IDs, delivery status, dedup | Open socket, update views |
| ConnectionManager | Socket lifecycle, connection state, retries, deadlines, queue drain | Know UITableView or UIKit rendering |
| WebSocketTransport / adapter | Test seam, translates vendor events | Own retry/queue logic |
| Scheduler | Cancellable delay and controllable time for tests | Generic timing framework |

Send flow: `ViewController → ViewModel.send() → MessageStore.enqueue() → ConnectionManager.drainIfPossible() → WebSocketTransport.send()`. After successful enqueue the ViewModel requests drain from the manager; the manager alone decides whether and when to send, including after handshake or acknowledgement. Store never sends and ViewModel never calls transport directly. All paths obey the serialized context and single in-flight invariant.

Use initializer injection for store/manager and transport factory/scheduler. Store and manager changes publish coherent snapshot to ViewModel; UI gets immutable data and never mutates source directly. Draft owner ViewModel; UITextView is presentation/editing surface. Protocol only when substitution needed. Use real store in tests, fake external effects. No use-case/repository layer, DI container, coordinator framework, generic networking framework, base view controller, protocol-per-class or multi-module architecture. No reason to split core target solely to run `swift test` on macOS.

Suggested structure (file count is not a goal):

```text
MiniChatSDK/
├── Package.swift
├── README.md
├── .gitignore
├── .swiftlint.yml
├── .swiftformat
├── docs/
│   └── PRD.md                 # Approved v0.3.1 baseline
├── Sources/MiniChatSDK/
│   ├── MiniChat.swift
│   ├── Models/                 # ChatMessage, ConnectionState
│   ├── Storage/MessageStore.swift
│   ├── Networking/             # WebSocketTransport, adapter, ConnectionManager
│   └── Chat/                   # ViewModel, ViewController, MessageCell, InputBar, ChatStyle
├── Tests/MiniChatSDKTests/      # Store, manager, VM tests + TestDoubles
├── Example/
│   ├── MiniChatExample.xcodeproj/
│   └── MiniChatExample/        # AppDelegate + simple endpoint screen
└── Server/                     # package.json, package-lock.json, server.js
```

**Acceptance criteria:**

- [ ] **ARC-01:** UI, VM, canonical store dan networking memiliki boundary jelas, vendor hidden.
- [ ] **ARC-02:** mock transport dan fake scheduler dapat menggantikan efek luar; state/queue unit-testable tanpa internet.
- [ ] **ARC-03:** satu owner per state, serial mutation, tidak ada global socket/retain cycle atau speculative abstraction.

## 11. Error and edge cases

| Scenario | Required behavior | Priority |
|---|---|---|
| Invalid config / factory before config | Recoverable error, no connection | P0 |
| Refused / hanging handshake | Deadline, bounded reconnect | P0 |
| Network loss during send / ack lost | Preserve head, resend same ID | P0 |
| Server opens but never echoes | Counter not reset until progress; failed after cap | P0 |
| Malformed / duplicate / stale / foreign frame | No wrong acknowledgement, no crash | P0 |
| Failure & close callbacks from same socket | One recovery only | P0 |
| Queue full / blank / oversized text | Clear validation feedback; no data loss | P0 |
| Rapid Send / Retry taps | Consume draft once / no parallel connect | P0 |
| Pop/dismiss / temporary background | Cancel tasks, safe lifecycle, no duplicate socket | P0 |
| Untrusted TLS | Default validation, fail connection | P0 |
| Idle half-open connection | May not detect immediately; next send timeout or socket event recovers | Known limitation / P1 heartbeat |
| Force quit | In-memory queue lost | Known limitation / P1 persistence |
| Advanced state restoration | Not promised | P1 |

Handle important failures with `do/catch`, `Result`, or explicit event error. No `try?` hiding meaningful errors, force unwrap runtime inputs, or `fatalError()` in recoverable flow. Log only useful diagnostics, never message bodies/credentials unnecessarily. Do not introduce generic error framework.

## 12. Automated testing and manual acceptance

### 12.1 XCTest priorities

At least three actual non-UI XCTest methods must verify backoff, queue FIFO and connection states. Additional regression scenarios are required where they support P0 behavior; counts below are not a goal. Tests use mock transport recording connect/send/close, fake scheduler with virtual time and cancellation, real store and deterministic inputs. No `sleep`, live server, public endpoint or random timings in unit tests. Test state plus observable side effects. No UI automation required for this brief.

| Test ID | Scenario / expected assertions | Priority |
|---|---|---|
| UT-01 | `testReconnectStopsAfterMaximumAttempts`: initial fails, delays 1/2/4/8/16, five automatic attempts, failed, no timer | P0 core |
| UT-02 | `testOfflineQueueDrainsInFIFOOrder`: offline A/B/C, only head sends, matching echo advances, queue empty | P0 core |
| UT-03 | `testConnectionStateTransitions`: idle → connecting → connected → reconnecting → connecting → connected; no connected before handshake | P0 core |
| UT-04 | Disconnect while A sending: same ID/head resends before B; write completion not sent | P0 |
| UT-05 | Counter reset conditions: handshake never resets or proves health; 10-second continuous idle resets/proves health; enqueue/send cancels window; deliberately fire cancelled stability callback after replacement within the same generation (even when idle again), assert no reset or false proof; matching echo proves health and resets, manual Retry resets; immediate flapping and no-echo loop exhaust | P0 |
| UT-06 | Exhaustion preserves failed queue, new message failed, manual retry requeues in order | P0 |
| UT-07 | Double failure, old-generation callback, duplicate handshake on current connected generation (no duplicate drain, state transition or timer change), duplicate Retry, and intentional termination; only one current attempt/timer, no reconnect after termination; lifecycle logic receiving a nonterminal/cancelled-dismissal signal retains active session | P0 |
| UT-08 | Connect/ACK deadlines include stalled write; echo before write completion confirms once; ACK after timeout and late completion ignored | P0 |
| UT-09 | Malformed, binary, oversized, foreign ID, mismatch, duplicate echo; no wrong ack or duplicate bubble | P0 |
| UT-10 | Blank/oversized/full queue, intentional repeated text vs repeated draft consumption, preservation of draft | P0 |
| UT-11 | Unconfigured/invalid URL and config snapshot, previous valid config unchanged | P0 |
| UT-12 | Deterministic lifecycle: proven healthy vs unproven connected generation, connecting, backoff, failed and terminated; healthy resume is free once, successor starts unproven, repeated suspension before proof must use the next backoff; retry #5 interrupted while connecting or after handshake but before health proof → foreground failed with original queue and no sixth connect; repeated notifications preserve budget; fake scheduler assertions | P0 |

Test methods may combine related assertions if clear. Fake scheduler should support deliberately invoking a captured cancelled callback for stale-event regression, not just removing it from its normal schedule. Tests involving public UIViewController factory use simulator/main thread; they do not replace three core non-UI tests. UT-07 verifies session lifecycle logic only; actual UIKit interactive-pop gesture/cancellation is verified manually in MT-08. Advanced background/foreground recovery testing beyond basic contract is P1.

- [ ] **TST-01:** minimum 3 meaningful non-UI XCTest tests (UT-01–03) executed and passed.
- [ ] **TST-02:** P0 regression behavior verified; tests deterministic and independent of network. UT-12 lifecycle accounting requires deterministic automated evidence.
- [ ] **TST-03:** exact test command, actual scheme/destination/toolchain and result recorded; no claims for unrun tests.

Example commands (discover actual scheme/destination first):

```bash
xcodebuild -list
xcodebuild -scheme MiniChatSDK -showdestinations
xcodebuild -scheme MiniChatSDK \
  -destination 'platform=iOS Simulator,name=iPhone 15,OS=17.5' test
```

Use package scheme or shared example scheme configured to run package tests; verify the command in actual environment and replace template in README. A UIKit package generally cannot use `swift test` on macOS/Linux as default. Build deployment target iOS 12 separately from simulator test results.

### 12.2 Manual acceptance matrix

| ID | Action | Pass criteria |
|---|---|---|
| MT-01 | Run local server + example | Loading → connected → empty, no crash |
| MT-02 | Send short, multiline, emoji, long word and many messages | Left/right bubbles, dynamic height/reuse, correct status and echo |
| MT-03 | Show/hide keyboard on empty chat, at bottom, and while reading older messages; rotate and dismiss on drag | Composer above keyboard, list shrinks; last message stays visible only if already at bottom; history position preserved; hide restores layout without extra inset, no warnings |
| MT-04 | Scroll history; use controlled mock event or temporary local echo delay to trigger incoming/status updates | Near-bottom auto-scroll; preserve reading position; test-only delay is not an SDK feature |
| MT-05 | Stop server, send A/B/C, restart before exhaustion | Queued, automatic recovery, FIFO |
| MT-06 | Keep server unavailable until failed; restart; Retry | Failed visible, original messages delivered in order |
| MT-07 | Rapid taps, invalid/overlimit/full input | No unintended duplicate, no draft loss |
| MT-08 | Begin an interactive navigation pop and cancel it; then complete a pop while reconnecting and reopen; background/foreground with pending | Cancelled gesture keeps original session/history/pending and creates no duplicate socket; completed pop cancels old timers/socket, reopening starts an independent session; background/foreground recovers safely within budget |
| MT-09 | Switch light/dark, large Dynamic Type, VoiceOver | Clean design, accessible, no clipping, readable state |
| MT-10 | Clean clone, resolve/build/test/lint | README commands work, no signing secrets for simulator |
| MT-11 | Runtime iOS 12 device if available | UI/network/reconnect works; otherwise explicitly mark untested |

Evidence: actual XCTest output and manual results (pass/fail/not run, device, toolchain, date). Two actual light/dark screenshots and a reconnect GIF are optional P1; they must represent real implementation.

## 13. Code quality and Ponytail

Use intended upstream [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail) skill unless existing approved variant specified. Before implementation, load the actual `SKILL.md`, use full mode, record revision if available. Do not claim it was invoked solely because PRD references it. Skill is development workflow, not runtime dependency. Review current code/callers, choose smallest complete change, prefer native APIs that support iOS 12, add only justified dependencies, verify behavior, commit coherent milestone. Do not sacrifice error handling, accessibility, security or tests for LOC reduction. Use `ponytail:` comments only if real trade-off merits explanation.

SwiftLint standard default rules, minimal config (validate tool version):

```yaml
included:
  - Sources
  - Tests
  - Example
  - Package.swift
excluded:
  - .build
  - DerivedData
  - Example/DerivedData
  - Server/node_modules
```

SwiftFormat (`nicklockwood/SwiftFormat`, not `swift-format`), standard defaults:

```text
--swiftversion 5.9
--indent 4
--linebreaks lf
--exclude .build,DerivedData,Example/DerivedData,Server/node_modules
```

Pin/document actual tool versions; `--swiftversion` is syntax baseline, not iOS target. Avoid broad rule disables or all opt-ins. If linter and formatter conflict, narrow documented adjustment. No generated/vendor code modification. Tools may run separately if compatible binaries require newer host; do not raise deployment target for tooling.

```bash
# Installation example, not a version pin
brew install swiftlint swiftformat
swiftlint version
swiftformat --version
swiftformat Sources Tests Example Package.swift
swiftformat Sources Tests Example Package.swift --lint
swiftlint lint --strict --config .swiftlint.yml
```

- [ ] **QLT-01:** actual Ponytail skill loaded before code implementation; smallest correct solution, no unnecessary abstraction.
- [ ] **QLT-02:** `.swiftlint.yml` and `.swiftformat` committed with standard rules/minimal justified adjustments, versions documented.
- [ ] **QLT-03:** formatter check and strict lint passed for project-owned code; no P0 placeholder or unsafe error swallowing.

## 14. Example app and local echo server

Example app is a true consumer, built from early milestone. Two screens maximum: endpoint screen with default `ws://127.0.0.1:8080`, editable URL, Open Chat, configuration error alert; second screen returned by SDK. Endpoint screen uses same neutral visual language, no duplicate chat UI. App imports only UIKit and SDK as needed. Host handles navigation and configuration errors. Commit Xcode project/shared scheme with relative SPM reference; simulator should require no paid account or secrets.

Server Node.js + `ws`: echo valid text frames verbatim to sender, no unsolicited greeting, no broadcast/auth/database; set maxPayload 64 KiB; version via lockfile. Bind loopback by default; optional LAN bind for trusted physical device network, not public Internet. Prefer immediate shutdown of demo clients on stop so offline demo is reliable; verify Ctrl+C closes socket and port can restart.

```bash
cd Server
npm ci
npm start
# expected: ws://127.0.0.1:8080
```

Open example project → choose documented simulator → run → open endpoint. Verify simulator loopback. Physical phone uses reachable Mac LAN IP, not phone localhost; configure local-network permission on relevant runtime if required, minimal ATS exception only in demo host if needed. SDK does not modify host policy. Optional public echo endpoint only if verified JSON-compatible; do not send sensitive content there. Tests never depend on it.

- [ ] **EX-01:** buildable example shared scheme imports local package, no internal service or copied chat code.
- [ ] **EX-02:** documented local server starts from lockfile and real WebSocket echo works.
- [ ] **EX-03:** offline/recovery demo reproducible with stop/restart; retry exhausted and manual Retry also demonstrable.

## 15. Git milestones

Incremental, genuine commits after actual coherent changes and verification. Commit titles illustrative; no fixed commit count or fabricated/retroactive history. Test with features, not only at end. Compatibility spike starts at M0 and is closed at M1 before feature expansion.

| Milestone | Work / exit evidence | Suggested commit |
|---|---|---|
| M0 | Init package, add `.gitignore` before first commit for build cache, IDE state, node_modules and secrets; save PRD in `docs/PRD.md`, load Ponytail, environment check, minimal facade placeholder for spike | `chore: initialize MiniChatSDK package` |
| M1 | Minimal example consumer, dependency and local echo spike, iOS 12 build gate | `feat: add minimal example consumer` |
| M2 | Lint/format configs, test scheme | `chore: configure SwiftLint and SwiftFormat` |
| M3 | Message model, validation and canonical store; core store tests | `feat: add message model and message store` |
| M4 | Finalize real transport adapter/local echo server from spike | `feat: integrate websocket transport and echo server` |
| M5 | Connection states, backoff, timeout/cancellation; UT-01/03 and related | `feat: implement automatic reconnect with backoff` |
| M6 | Offline FIFO, ACK, stable ID, recovery counter integration; UT-02 and regression | `feat: implement offline FIFO message delivery` |
| M7 | ViewModel snapshot, draft and intents | `feat: bind chat view model and state` |
| M8 | UIKit message list and clean bubbles with style tokens | `feat: build UIKit chat bubbles and message list` |
| M9 | Composer, keyboard, safe area, scroll | `feat: implement composer and keyboard handling` |
| M10 | Actual connection/delivery states, appearance/accessibility, complete facade/example | `feat: add connection and delivery state presentation` |
| M11 | Fill regression gaps and fix discovered issues | `test: cover networking and lifecycle edge cases` |
| M12 | Clean-clone build, manual demo, actual results, README | `docs: document integration and design decisions` |

If M1 already implemented server/transport completely, do not duplicate work or create empty M4 commit; merge milestones naturally. Temporary spike code removed when no longer used. Keep build outputs, DerivedData, IDE user state, credentials, node_modules out of Git; commit relevant example package resolution and server lockfile. Each feature commit ideally buildable.

- [ ] **GIT-01:** several genuine commits reflect setup/features/tests/docs; no one-shot dump or fabricated history.
- [ ] **GIT-02:** clean submission and reviewer-accessible repo; no secrets/generated caches; lockfiles and shared scheme where needed.

## 16. README and reviewer delivery

README reviewer-first, preferably English, concise. Quick start must work without reading PRD.

1. Overview and features: reusable SDK, echo-only, iOS 12 deployment.
2. Requirements: actual Xcode/Swift/macOS/Node versions and verified runtimes.
3. Quick Start: clone, `npm ci`/`npm start`, actual example path, scheme, destination, endpoint and sample result.
4. SDK Integration: SPM URL/local reference, import, two public calls, error handling.
5. Architecture and design: MVVM diagram, vendor compatibility rationale, UIKit/neutral UI, in-memory choice.
6. Reliability: counter/reset/backoff, 10-second stability window, FIFO, timeout, echo semantics and lifecycle boundary (only proven healthy generations qualify for a free resume; unproven generations use remaining budget).
7. Tests and Code Quality: exact successful commands, test results/environment, SwiftLint/SwiftFormat versions and Ponytail revision if available.
8. Known Limitations: runtime iOS 12 status, no persistence after end session, echo-only, server duplicate possibility, half-open detection without heartbeat, exact dependency pin conflict, no production background guarantees.
9. If I Had More Time: durable offline outbox, server ACK/idempotency, heartbeat/jitter, CI, history scaling (ranked; no feature wishlist).
10. Demo instructions: stop/restart server, demonstrate automatic FIFO recovery and manual Retry.

- [ ] **DOC-01:** reviewer can run local demo and tests from README without guessing setup, commands, target or scheme.
- [ ] **DOC-02:** design decisions, actual compatibility evidence and trade-offs, future improvements and limitations accurately documented.

## 17. Definition of Done and submission checklist

- [ ] All P0 IDs in section 2 have actual evidence; no known P0 blockers hidden.
- [ ] `.iOS(.v12)`, compatible dependencies and iOS 12-target compile verified; runtime status stated separately.
- [ ] Public API minimal; independent example integration successful.
- [ ] Real WebSocket echo and FIFO recovery demonstrated, reconnect capped per recovery cycle including interrupted unproven generations, expected-state checks and stale timer/event cancellation verified.
- [ ] UIKit left/right dynamic bubbles, keyboard, auto-scroll, clean light/dark, all states and accessibility checked.
- [ ] XCTest core and P0 regression evidence recorded; lint/format passed.
- [ ] No unused public API, dead UI action, speculative abstraction, known crash or retain cycle in tested scenarios.
- [ ] README clean-clone instructions tested, example project/shared scheme and local server committed.
- [ ] Git history incremental, repository clean and reviewer can access it.

### 17.1 Reviewer demo script (3–5 minutes excluding setup)

1. Show manifest, deployment target and two public calls in example app.
2. Run server and open chat; show connected/empty state, short + multiline messages, dynamic bubble and keyboard.
3. Stop server; enqueue A/B/C; restart within retry cap. Show queue statuses, echo order and no duplicate outgoing bubbles.
4. If time permits show exhaustion and manual Retry; explain same queue retained.
5. Show core XCTest results, style checks, Git log and README limitations. Explain why dependency is needed for iOS 12, why in-memory queue is sufficient for scope, and why matching echo is not production delivery guarantee.

### 17.2 Future improvements

| Priority | Improvement | Rationale |
|---|---|---|
| 1 | Durable outbox and history | Survive app/session restart; atomic persistence and privacy |
| 2 | Production ACK and server idempotency | Distinguish delivery confirmation and safely dedup server effects |
| 3 | Heartbeat, reachability hints/jitter | Detect silently dead sockets and reduce synchronized retries |
| 4 | CI build/test/lint | Reproducibility with compatible runner |
| 5 | History cap/pagination, advanced lifecycle/accessibility QA | Long-lived sessions and larger usage |

## 18. Assumptions and open validation items

- In-memory queue, one independent session per created controller, echo-only JSON, two throwing APIs, numerical limits, local Node server, monochrome design tokens and Xcode 15.4 reference are implementation choices, not additional employer requirements. Disk persistence is P1 unless evaluator explicitly requires restart survival.
- Starscream 4.0.8 is **candidate only**. Upstream versioned WebSocket source was accessible, but the versioned manifest could not be fetched in this revision. Actual dependency graph/build and runtime must be checked at M1. Apple support table confirms the reference Xcode range; it does not establish this package is compatible.
- ChatGPT-inspired UI is conceptual original design direction, not audited exact current ChatGPT app styling. No copied assets, logo or AI features. Style values may be adjusted for readability/accessibility, without changing mandatory behavior.
- No SDK code, Git repo, server, unit tests, or runtime verification is delivered by this PRD. All checkboxes are pending implementation. If an implementation constraint conflicts with acceptance criteria, document the blocker/trade-off before changing scope, do not silently remove required features.

### References

- User-provided take-home brief + additional engineering requirements; `MiniChatSDK_PRD(1).md` (version 1.0); preceding senior iOS review; user design direction — primary inputs.
- [Apple Xcode support and system requirements](https://developer.apple.com/xcode/system-requirements/) and [Xcode 15.4 release notes](https://developer.apple.com/documentation/Xcode-Release-Notes/xcode-15_4-release-notes) — reference toolchain, deployment/device/simulator ranges.
- [Apple URLSessionWebSocketTask](https://developer.apple.com/documentation/foundation/urlsessionwebsockettask) and [TN3151 choosing networking API](https://developer.apple.com/documentation/technotes/tn3151-choosing-the-right-networking-api) — platform availability.
- [Starscream releases](https://github.com/daltoniam/Starscream/releases) and [4.0.8 WebSocket source](https://github.com/daltoniam/Starscream/blob/4.0.8/Sources/Starscream/WebSocket.swift) — candidate adapter source, not build validation.
- [Ponytail skill](https://github.com/DietrichGebert/ponytail/blob/main/skills/ponytail/SKILL.md), [SwiftLint](https://github.com/realm/SwiftLint), [SwiftFormat](https://github.com/nicklockwood/SwiftFormat), [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/).

---

**Implementation rule:** implement the smallest maintainable solution that meets every mandatory acceptance criterion. Verify compatibility first, keep host integration minimal, communicate failures visibly, and prefer working, tested behavior over architectural sophistication.
