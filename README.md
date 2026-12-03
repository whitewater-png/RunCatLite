# RunCatLite

A tiny macOS menu-bar app: a cat runs in your menu bar, and its speed follows CPU load.

**Unofficial.** This is an independent reimplementation inspired by
[RunCat Neo](https://github.com/runcat-dev/RunCatNeo) / [RunCat](https://github.com/Kyome22/RunCat).
It is **not affiliated with, endorsed by, or supported by** the RunCat project or Kyome22.
Only the cat artwork is borrowed (Apache-2.0, unmodified); all code here is original.

## Why another one?

The upstream app is built with Xcode and a full SwiftUI/SPM stack. This one keeps only the
"running cat and a few numbers" part, written with AppKit + Core Animation:

- **Zero dependencies.** No SwiftUI, no SPM package resolution.
- **No Xcode required.** Builds with the Command Line Tools alone (`swiftc`).
- **No network, no telemetry, no purchases.**
- Cat animation speed follows CPU load (or a fixed speed from the menu).
- Click the cat for storage / memory / battery / GPU and a 2-minute sparkline history.

## Measured footprint (M4 Max / macOS 27.2.1)

| Item | Value |
|---|---|
| App bundle | 204 KB |
| Executable | ~155 KB |
| Memory (footprint) | ~13 MB at launch, ~24–28 MB after opening the menu once |
| Memory (RSS) | ~95 MB |
| CPU (idle) | 0.0% |

For reference, the original RunCat v12.4 measures 41 MB footprint / 113 MB RSS / 4.0 MB bundle.
That build also ships settings UI, multiple runners and metrics dashboards, so it is not a
like-for-like comparison.

Graph drawing cost (`tools/graph_cost_probe.swift`, 240×60, 60 points, no PNG encoding):

| Redraw rate | Per call | Average CPU |
|---|---|---|
| Every 2 s (what the menu does) | 0.62 ms | 0.03% |
| 10 fps | 0.48 ms | 0.48% |
| 30 fps | 0.39 ms | 1.18% |

## Build

```sh
./build.sh          # produces build/RunCatLite.app (arm64-apple-macos13.0)
open build/RunCatLite.app
```

Requires macOS 13+ at runtime and a Swift 6.x toolchain to build. No Xcode project,
no asset catalog, no package resolution.

## Install / update / uninstall

```sh
./install.sh        # replaces /Applications/RunCatLite.app safely (pkill → rm → ditto → open)
```

Uninstall: turn "Launch at login" off in the menu, then
`rm -rf /Applications/RunCatLite.app` and `defaults delete local.runcatlite`.

## Menu

Opening the menu refreshes everything:

- History graph: CPU and memory, last 2 minutes (2 s × up to 60 samples), drawn only while open
- Storage: free / total (usage %)
- Memory: used / installed (usage %, swap)
- Battery: charge %, charging state, time remaining, cycle count
- GPU: name, utilization, and GPU memory **in use / allocated** (Apple Silicon uses unified
  memory, so there is no separate VRAM; the figure is device-wide, not per-app)
- Running speed: auto (CPU-linked) / slow 0.5× / normal 1× / fast 2×
- Launch at login (SMAppService)
- Quit

Clicking an info row copies it to the clipboard.

Notes:

- Memory usage is "internal pages (minus purgeable) + wired + compressed" — an approximation that
  does **not** match Activity Monitor's number exactly.
- GPU utilization comes from an undocumented IOAccelerator key (`Device Utilization %`); on some
  machines or OS versions it is unavailable, in which case the app shows "unavailable" instead of
  failing.
- Battery reporting covers the internal battery only (UPS devices are ignored).

## Verification helpers

```sh
swift tools/render_probe.swift Assets /tmp/probe.png white   # layer compositing check
swift tools/graph_cost_probe.swift 2 10 --no-encode          # drawing cost
/Applications/RunCatLite.app/Contents/MacOS/RunCatLite --print-info   # print current values
```

## Limitations

- One runner (5 frames in `Assets/`). No custom runners, no dashboard, no settings window.
- arm64 only; Intel Macs are untested.
- Display reconfiguration and sleep/wake behaviour are untested.
- Ad-hoc signed, so it provides no tamper detection. Rebuilding changes the cdhash.

## License and attribution

- Code: Apache License 2.0 — see `LICENSE`.
- Cat artwork: Kyome22 / RunCat Neo, Apache License 2.0, unmodified.
  Source commit and file hashes are recorded in `LICENSE-NOTICE.md`.

---

# RunCatLite（日本語）

メニューバーで猫が走る、最小構成の macOS アプリ。猫の速さは CPU 負荷に連動します。

**非公式**です。[RunCat Neo](https://github.com/runcat-dev/RunCatNeo) /
[RunCat](https://github.com/Kyome22/RunCat) に着想を得た独立実装で、
本家および Kyome22 氏とは**関係ありません**（許諾・サポートも受けていません）。
借用しているのは猫の画像素材（Apache-2.0・無改変）のみで、コードはすべて独自実装です。

## これは何か

- 依存ライブラリ 0 件。SwiftUI も SPM も使わない（AppKit + Core Animation のみ）
- **Xcode 不要**。Command Line Tools だけでビルドできる
- ネットワーク通信・課金・テレメトリなし（値の取得は読み取り専用のシステムコールのみ）
- CPU 使用率に応じて猫の走る速さが変わる（メニューで固定も可）
- クリックすると ストレージ／メモリ／バッテリー／GPU と、直近2分の履歴グラフが出る

## サイズと消費リソース（実測・M4 Max / macOS 27.2.1）

| 項目 | 値 |
|---|---|
| アプリ全体 | 204 KB |
| 実行ファイル | 約 155 KB |
| メモリ（フットプリント） | 起動直後 約13 MB / メニューを一度開くと 約24〜28 MB |
| メモリ（RSS） | 約 95 MB |
| CPU（アイドル時） | 0.0% |

参考: 本家 RunCat v12.4 は フットプリント 41MB / RSS 113MB / バンドル 4.0MB。
ただし設定UI・複数ランナー・メトリクス表示を含むため、同条件の比較ではありません。

グラフ描画のコスト（`tools/graph_cost_probe.swift`、240×60・60点・PNGエンコード無し）:

| 描画頻度 | 1回あたり | 平均CPU |
|---|---|---|
| 2秒ごと（メニュー内グラフ） | 0.62 ms | 0.03% |
| 10 fps | 0.48 ms | 0.48% |
| 30 fps | 0.39 ms | 1.18% |

## ビルド

```sh
./build.sh          # build/RunCatLite.app ができる（arm64-apple-macos13.0）
```

## インストール / 更新 / アンインストール

```sh
./install.sh        # 稼働中でも安全に置き換える（pkill → rm → ditto → open）
```

アンインストールは、メニューで「ログイン時に起動」をオフにしてから
`rm -rf /Applications/RunCatLite.app` と `defaults delete local.runcatlite`。

## メニュー

- 履歴グラフ：CPU とメモリの直近2分（2秒×最大60点）。開いたときだけ描画
  - ラベルは他の行と同じ左位置、グラフの右端は区切り線の右端に合わせる
  - 幅は「一番長い行の文字幅」と「メニュー幅」から算出（値の桁が変わっても追従する）
- ストレージ：空き容量 / 全体（使用率）
- メモリ：使用量 / 搭載量（使用率・スワップ）
- バッテリー：残量%・充放電状態・残り時間・サイクル数
- GPU：名前・使用率・メモリ（使用中 / 確保）
  - 統合メモリなので VRAM はありません。値は GPU デバイス全体のもので、アプリ単体の使用量ではありません
- 走る速さ：自動（CPU連動）／ゆっくり0.5x／ふつう1x／はやい2x
- ログイン時に起動（SMAppService。承認待ちなら案内を表示）
- 終了

各行をクリックすると、その内容をクリップボードにコピーします。

注意:

- メモリ値は「内部ページ（パージ可能分を除く）+ ワイヤード + 圧縮」の目安で、
  Activity Monitor の「使用済みメモリ」とは一致しません
- GPU 使用率は非公開キー（`Device Utilization %`）由来のため、環境によっては取得できません
- バッテリーは内蔵バッテリーのみ対象（UPS は表示しません）

メニューを開かずに値を確認するには:

```sh
/Applications/RunCatLite.app/Contents/MacOS/RunCatLite --print-info
```

## 検証用ツール

```sh
swift tools/render_probe.swift Assets /tmp/probe.png white   # レイヤー合成の確認
swift tools/graph_cost_probe.swift 2 10 --no-encode          # 描画コストの実測
```

## 制限

- 猫は1種のみ（`Assets/` の5フレーム）。カスタムランナー・ダッシュボード・設定画面は無い
- arm64 のみ（Intel Mac は未検証）
- ディスプレイ構成変更やスリープ復帰の挙動は未検証
- ad-hoc 署名のため改ざん検知の役割は果たさない。再ビルドで cdhash が変わる

## ライセンス

- コード: Apache License 2.0（`LICENSE`）
- 猫の画像素材: Kyome22 / RunCat Neo、Apache License 2.0、無改変
  （由来コミットとハッシュは `LICENSE-NOTICE.md` に記載）
