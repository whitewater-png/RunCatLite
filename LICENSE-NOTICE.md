# Third-party assets and changes from upstream / サードパーティ素材と変更点

## Cat artwork / 猫の画像（Assets/cat-frame-0..4.png）

- Source / 出典: RunCat Neo
- Author / 作者: Kyome22 (Takuto Nakamura)
- Repository: https://github.com/runcat-dev/RunCatNeo
- Upstream commit: `bfcd00197f82ab468c158fc60edcccbf6dd7be91` (2026-12-02)
- Upstream path: `LocalPackage/Sources/UserInterface/Resources/Media.xcassets/Runners/Cat/cat-frame-N.imageset/cat-frame-N.png`
- License: Apache License 2.0 (full text in `LICENSE`)

The artwork is **unmodified** (MD5 matches upstream).

| File | MD5 |
|---|---|
| cat-frame-0.png | 359ff99e27b3fa7a874b994b935ef863 |
| cat-frame-1.png | 6b20f36f83f5f21ed94eb9c899c33070 |
| cat-frame-2.png | c6f1e6f6e1f0b68e6f4111358b1e81f7 |
| cat-frame-3.png | 7cff0dfeed5842a40aee12c90f334032 |
| cat-frame-4.png | e5a625c436dbd16a1e40294f08460db9 |

## Changes from upstream (Apache License 2.0, §4(b))

This repository is **not** a fork of the upstream source tree; it is an independent
reimplementation. Relative to RunCat Neo:

- All Swift sources were written from scratch with AppKit + Core Animation
  (no SwiftUI, no Swift Package dependencies, no Xcode project).
- No upstream source file is copied. Only the cat artwork listed above is reused.
- Functionality is intentionally reduced: one runner, no custom runners, no dashboard,
  no settings window, no StoreKit / network features.
- Added: menu-bar monitor panel (storage / memory / battery / GPU) and CPU/memory sparklines.

## 変更点（Apache License 2.0 §4(b)）

本リポジトリは上流のソースツリーのフォークではなく、独立した再実装です。RunCat Neo との違い:

- Swift のソースはすべて AppKit + Core Animation で新規に実装（SwiftUI・SPM 依存・Xcode プロジェクト不使用）
- 上流のソースファイルは流用していません。再利用しているのは上記の猫の画像のみです
- 機能は意図的に縮小（ランナー1種、カスタムランナー・ダッシュボード・設定画面・課金・通信なし）
- 追加: メニュー内のシステム情報パネル（ストレージ／メモリ／バッテリー／GPU）と CPU/メモリのスパークライン

Apache License 2.0 §4 に基づき、ライセンス全文（`LICENSE`）を同梱しています。
