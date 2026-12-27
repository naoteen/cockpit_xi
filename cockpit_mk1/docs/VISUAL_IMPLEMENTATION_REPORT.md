# TERN Mk.I　表示改修と性能評価

2026-12-24　[追加仕様](../../COCKPIT_MK1_VISUAL_REFINEMENT_SPEC.md)　[音響実装](AUDIO_IMPLEMENTATION_REPORT.md)　[同一視点の比較スライダー](av/index.html)

## 起動と評価

このPCのゲームは `software` 配下の Godot 4.8 stable、GL Compatibility、Jolt を使用。`cockpit_mk1` で PowerShell を開き、次のうち1つを実行する。`tools.local.json` は移動済みの Godot、Blender、同梱 Python を指すよう修正した。通常起動の上限は従来通り標準720pで30、HDで60 FPS。

```powershell
.\tools\Start.ps1 -Preview ground -HD -Sound
.\tools\Start.ps1 -Preview dusk -HD
.\tools\Start.ps1 -Preview systems -HD -Sound
.\tools\Start.ps1 -Preview audio
```

- 地上は `ground`、飛行中は `day`、`dusk`、`night`、`bank`、`landing`。施設と塔は `facility`、`tower`。視線は `left`、`rear`、`up`、`down`。表示は `ir`、`systems`、`land`、`train`、`display`。異常は `fault`、`jam`、`ack`、`off`。
- 右短押しで見回し、右長押しでMFD操作、F1正面、F2下方、F4表示密度。Vは外界のみ DAY → NIGHT → DUSK、BはHUDのみ DAY → DUSK → NIGHT。Pで電源断と復帰、Jでプレビュー異常の切替、Mで一括ACK。`-Sound` を付けると同じ確定イベントを試聴できる。Jの切替は正常な `day` からの試験を推奨。機体操作と訓練開始はプレビューでは無効。
- F12で `runs/player` にPNGと表示条件JSONを保存。`Start.ps1` 経由ではGitリビジョンを環境変数で渡す。通常プレイは従来のPNG保存を維持。プレビューは独立した観測コピーで、飛行ログと通常設定に書き込まない。
- Escで外界とHUDスタイル、各画面の輝度、操作ガイド、分割線、座標ラベル、音量を変更。通常飛行の設定は再開時に保存。MAIN → DISPLAY の GRID は格子、COORD は文字、IR はモノクロ外界。COORD は GRID 有効時に描画。旧HUD夜間設定は NIGHT に移行。

## 比較画像

| 視点 | 変更前 | 統合後 |
|---|---|---|
| 正面 | [DAY](av/before-day.png) | [DAY](av/after-day.png) · [DUSK](av/after-dusk.png) |
| 下方 | [3画面](av/before-down.png) | [飛行計器](av/after-down.png) · [系統と脚](av/after-systems.png) · [ACK](av/after-ack.png) |
| 自由視点 | [左](av/before-left.png) | [左](av/after-left.png) · [後方](av/hd720-rear.png) |
| 施設 | [着陸](av/before-facility.png) | [着陸](av/after-facility.png) · [塔](av/after-tower.png) |
| IR | [白黒](av/before-ir.png) | [白黒](av/after-ir.png) |

同一姿勢で [HUDだけ](av/hud-day.png)、[HUDとMFD](av/instruments-day.png)、[背景だけ](av/terrain-day.png) も保存した。これらは開発途中の段階比較。最終版の地上 [DAY](av/after-ground.png) と [DUSK](av/sunset-ground.png) は同じ地上姿勢。720pで [設定](av/check-day.png)、[異常](av/hd720-fault.png)、[電源断](av/hd720-off.png)、[TRAIN](av/hd720-train.png)、[DISPLAY](av/hd720-display.png)、[夜](av/hd720-night.png) も出力した。

変更前は `888473e115913ca330f66e7d17fc6f6962d91174` を基にした作業中の版。以前のHUD・訓練・操縦調整を含むコピーを `runs/setup/pre-av` に保存した。前後5組のカメラ、機体変換、解像度、IR、センサー値は同一。旧プレビューで脚収納時も展開要求が残っていたため、固定データの `gear_down` のみ実表示に合わせた。PNGと同名のJSONを参照。

## 改修点

- `scripts/ui/visual_profile.gd`、`panel.gd`、`spherical_hud.gd` で白青の主線 #DCE8F5、補助 #9EACCF、航法 #8DE7EF、注意 #FFC47A、重大 #FF7969 を共用。1080pで主数値42 px、補助線1.5 px、分割円弧2.1 px、警告約4 px。文字縁は論理1 px、夕夜は重要記号に限定した薄いハロー。輝度0.35〜1.25、HUDは過大な増光を抑え警報に下限を設定。暗い二重線と標準時の座標文字を減らし、速度・高度の横視点補助を追加。±90°の機体固定警告、XY目盛、訓練周期、投影・遮蔽は維持。
- `mfd.gd`、`mfd_pages.gd`、`cockpit.gd` は中央1024×768、左右512×512の2D SubViewportを再利用。自発光相当の画面にはフォグを適用せず、ベゼルには既存の面取りと合金材を使用。ELEC は始動・補助負荷・母線、PROP は4ノズルと合計揚力、FLIGHT は姿勢円弧、SYSTEMS と LAND は機体と脚、THERMAL は流量と温度、GEAR は展開率と支持数、ALERT は5件単位と NEXT。ノズル別出力や各脚別の接地判定は観測にないため作図しない。
- `range.gd`、`preferences.gd`、`preview_data.gd`、`annunciator.gd` で設定、プレビュー、同一イベントによる警報表示と音響を接続。`plant.gd` は既存の重大度リストを共有定数に抽出した。判定、数値、観測契約は不変。
- `range_art.gd`、`facility_art.gd` で空、方向光、環境光、霞を切替。従来の塔は明色の単色ブロックだったためコンクリート、塗装金属、継ぎ目に変更。旧7角柱の遠景は初期化時の固定seedで生成する2層の稜線、法線、既存の岩肌へ変更。遠景は衝突なし。`-LegacyArt` で既存の簡易描画にも切替可能。素材は本プロジェクト内の手続き生成物を再利用。再生成は `.\tools\Build-Assets.ps1 -FacilityOnly`。第三者素材やフォントの同梱なし。[素材台帳](ASSETS.md) を参照。

## 実測

RTX 4070 12,282 MiB、ドライバ610.88。`facility` 固定、1920×1080ウィンドウ、1280×720論理キャンバス、VSync無効、5秒ウォームアップ後60秒、併用のみ30秒。各1回。WDDMのGodotプロセス専用・共有とRAMはサンプル最大、GPU使用率はデバイス全体の平均。CPUはプロセスCPU時間を経過時間で割った論理コア相当。各行のグラフィック負荷は静止プレビューであり実飛行の最悪値は未測定。

| 条件 | 平均FPS | p50 / p95 / p99 ms | 専用 / 共有 MiB | RAM MiB | CPU | GPU % | GPU全体最大 MiB |
|---|---:|---|---|---:|---:|---:|---:|
| 変更前 | 154.69 | 6.287 / 7.445 / 9.358 | 130.0 / 32.7 | 261.8 | 1.00 | 36.7 | 8152 |
| HUD・MFD中間版 | 147.50 | 6.631 / 7.628 / 9.327 | 132.0 / 32.7 | 261.4 | 1.00 | 36.5 | 8175 |
| 統合版・発音なし | 154.44 | 6.382 / 7.017 / 7.587 | 132.0 / 36.7 | 268.9 | 1.00 | 42.1 | 8161 |
| 統合版・4ループ | 153.31 | 6.431 / 7.091 / 7.587 | 132.0 / 36.7 | 280.1 | 1.00 | 40.7 | 8117 |
| 同上・60上限 | 60.00 | 16.664 / 16.732 / 16.826 | 132.0 / 36.7 | 268.5 | 0.49 | 38.8 | 8159 |
| 同上・上限解除・Qwen推論併用 | 97.64 | 9.996 / 14.238 / 15.143 | 132.0 / 36.7 | 268.6 | 1.00 | 35.1 | 8178 |

統合版の最終フレームは159描画コール。変更前比で専用メモリは約2 MiB増加。p95は全条件で33 ms以内。最大使用時のデバイス空きは4,104 MiB。測定ばらつきがあるため速度改善は断定しない。Qwenはロード状態を維持し、併用条件だけ推論負荷を掛けた。`qwen4-35b-a3b`、同一44入力・384生成トークン、温度0。単独と併用の初回ストリーム片は1.18 / 0.36秒、生成は12.83 / 12.94 tokens/s、総時間は31.03 / 29.95秒。推論トークンを含む固定長ベンチで、最終回答の表示時間とは異なる。キャッシュや開始時刻の差を含む。コンテキスト設定は変更していない。

[計測集計](av/summary.json) · [単独](av/llm-alone.json) · [併用](av/llm-concurrent.json) · [回帰試験](av/regression.txt)。生のフレーム統計とCSVは `av/` 配下。再計測は新しいLabelを指定する。

```powershell
.\tools\Compare-AV.ps1 -Label retest -Views facility -Seconds 60 -Extra "--sound"
.\tools\Compare-AV.ps1 -Label review -Views day,down,left,ir,dusk
```

`tools/summarize_av.py` で集計。`tools/measure_local_av.py` は既存LM Studioへの固定長ストリーム試験用。135/135合格。既存の操縦・着陸、電装、冷却、故障、訓練、ミサイル衝撃、コリジョン、自由視点、MFD入力を含む。MK4 Python APIとMK5ゲーム内チャットは[既存の未実装項目](../md/ToDo.md)で試験対象なし。人による可読性評価、実パッド、他の画面比率、飛行中の長時間計測は NOT_RUN。
