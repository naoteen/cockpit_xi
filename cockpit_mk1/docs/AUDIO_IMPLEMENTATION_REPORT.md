# TERN Mk.I　音響実装・検証

2026-12-24　[追加仕様](../../COCKPIT_MK1_AUDIO_SPEC.md) · [音響プレビュー画面](av/check-audio.png) · [表示と性能測定](VISUAL_IMPLEMENTATION_REPORT.md)

## 操縦なしでの確認

`cockpit_mk1` から PowerShell で起動する。初めは小さめの再生音量で試す。

```powershell
.\tools\Start.ps1 -Preview audio
.\tools\Start.ps1 -Preview ground -HD -Sound
```

1. 音響専用シーンで20種類から選ぶ。BURST は約1秒の機銃15連射。単発音は1回、ループ素材は STOP まで反復する。POWER は給電切替。PROP と FAN の 0 / 50 / 100% で混合する。表示は同時発音数の最大とMasterバスのピークメーター。
2. SEQUENCE は情報、認識、機器警報、架空の緊急通知、残存警報、ACK、復帰の順で約15秒。SUSTAIN は継続、COMPETE は訓練と機器警報の競合。ACK は機器警報の音のみを止める。緊急通知の試聴を切るには STOP。
3. 統合シーンで J を押すと GEAR JAM、M でACK、Jで解除。再度Jで再発を試せる。Pで消灯と復帰、F2で3枚の画面を確認。実機体や飛行履歴に送らない。通常プレイのEsc設定で総合、機内・推進・機械、UI・情報、警報を個別調整できる。試聴シーンは独立した既定値を使用。

## 素材と再生成

`tools/sounds.py` と [設定](../apps/cockpit_mk1/config/audio_profile.json) から [20種類のWAVとマニフェスト](../apps/cockpit_mk1/assets/audio/manifest.json) を生成。PCM16、モノラル、48 kHz、計38.803秒。参照素材の取り込みやゲーム中の音源合成はない。従来の24 kHzの9素材は保持し、新しい再生経路には含めない。既存の機械音に使われていた一部周波数を引き継ぎ、振幅、帯域ノイズ、包絡を調整した。

```powershell
$t = Get-Content .\tools.local.json -Raw -Encoding UTF8 | ConvertFrom-Json
& $t.python .\tools\sounds.py
& $t.python .\tools\sounds.py --check
& $t.godot --headless --path .\apps\cockpit_mk1 --import
& $t.godot --headless --path .\apps\cockpit_mk1 --script res://tests/audio_check.gd
```

再生成前のA/B比較には `assets/audio` とプロファイルを別名の `runs` ディレクトリへコピーする。Pythonは開発時のみ。各素材のseed、時間、peak/RMS、ループ、端点差、最大差分、SHA-256を記録。環境音は整数周期成分と帯域制限したノイズのクロスフェード、単発音は短いフェードで接続。5ループはインポート時に非圧縮を指定し、再生時にサンプル単位の終点を設定。最も大きい単体ピークは−6.801 dBFS。同設定で全WAVとマニフェストがバイト一致。ループの端点差と傾き差は各素材の内部最大サンプル差以内。繰り返し聴取によるクリック確認は未実施。

## 接続と優先順位

`scripts/ui/annunciator.gd` が確定済み観測、既存のACK集合、確定操作、訓練フェーズを受ける。`scripts/range.gd` が同じID付きイベントを `panel.gd` と `sound.gd` に同期配送し、右MFDには同じ発生IDとACK状態を渡す。機器警報の重大度は `plant.gd` の既存リストを共有。再通知は表示を再開させない。センサーは従来の10 Hz。通知を受けたフレームで再生を要求し、音声出力デバイスまでの実時間遅延は未測定。

| 根拠 | 音と挙動 |
|---|---|
| 計器給電・冷却流量・発電ONLINE・実駆動電力 | 電装59 Hz主体、送風、発電、推進の4ループ。定格は機体設定。要求推力で音量を変えない |
| STARTING、ONLINE、BUS 接続 | 起動音、完了・接続音。失敗や中断時に起動音を停止 |
| EXT / RET 終了・接地立ち上がり・既存の IMPACT | 脚モータ、停止、接地、機械的衝撃。訓練ミサイル命中から新たな損傷を推定しない |
| MFD選択変更、操作受理・拒否、IR・GRID・COORD・HUD変更 | ui_click、ui_accept、ui_reject、mode_change |
| PAD到着・次目的地の確定 | info_popup。668 Hzを3回。表示更新や視線移動では鳴らない |
| 既存の訓練 LOCK、LAUNCH、発射成立 | contact_acquired は306 Hzの低い持続、urgent_notice は513 Hzの短音4回を1.2秒間隔、shot は186 msの発射音。旧訓練試験の群長0.7秒超を保つため緊急音を4回とした |
| IMPACT、GEN FAULT、HEAT TRIP、DERATE、PWR LIMIT、GEAR JAM | system_warning。594 / 416 / 491 Hzの切替を2秒間隔。他の既存注意は caution を原則1回 |

優先度は訓練緊急、重大機器、注意・情報、UI、機械・環境。警報は1系統。上位終了後に残る未ACKの機器警報へ戻る。ACKは機器警報全件を確認し、訓練の LAUNCH には影響しない。新規発生には別IDを付与。電源断時は停止、ポーズ時はゲームと共に停止。専用バスは CockpitAmbience、CockpitPropulsion、CockpitMechanical、CockpitUI、CockpitInfo、CockpitAlert の6系統。初期値は順に −12 / −10 / −9 / −12 / −8 / −3 dB。警報中は機内と推進を4.5 dB、約50 msで下げ、約250 msで復帰。UIとINFOは抑制し、低位通知を後からまとめて流さない。

## 低域と機銃の改修

発電・電装・推進には近い周波数を重ねてうなりを加えた。警報は低い副音を少しずらして重ね、反復間隔と優先順位を維持した。機銃は発射直後の破裂音、低い共鳴、19 msと41 ms後の機械音、短い反射音など6層を合成した。3つの再生枠を交代で使い、音程をわずかに変えて余韻を残す。

- 変更前の26c15e2と比較。素材を200 Hzの一次ローパスに通した実効レベルは、機銃で+2.46 dB、推進で+2.45 dB、発電で+2.39 dB、緊急通知で+4.75 dB。
- 回帰139/139。音響試験はBURSTの15発と停止を確認。最大音量の混合試験は44.1 kHz、110,592フレーム、15発、最大11音、欠落0、ピーク−5.97 dBFS。実機のスピーカーでの聴感は未評価。
- [発射プレビュー](AR_TRAINING.md) を60 Hzで実行し、LOCK → LAUNCH → WAIT → LOCK と警報の再発を確認。地上静止の条件で最高点20.28 m、最高速度52.0 m/s。機体位置と飛行記録は不変。

## 初版の評価

- [回帰135/135](av/regression.txt) でバス、ループ、イベントID、重複排除、反復、割り込み、ACK、再発、給電、始動失敗、冷却・脚停止、消音と表示の独立を確認。プレビューは `scenes/audio_preview.tscn` と `scripts/ui/audio_preview.gd`。本体と同じ再生器を使用。
- [内部ミックス試験](av/audio.txt) は全単音の起動とシナリオ順序を検査。さらに通常は抑制するUI・情報音も強制的に重ね、音量設定を最大にしてGodotのMasterを取得。ダミー出力44.1 kHz、110,592フレーム、欠落0、最大10音、−8.78 dBFS。目標−1 dBFS以下。スピーカー出力の測定ではない。
- 1080p静止プレビューで発音なしと4ループ再生時のp95は7.017 / 7.091 ms。差は0.074 ms。両方とも素材をロード済み。描画・CPU・メモリとQwen併用は[性能表](VISUAL_IMPLEMENTATION_REPORT.md)を参照。
- **NOT_RUN**　ヘッドホンとスピーカーでの聴き分け、長時間の疲労感、全ループ境界の聴感、実デバイス遅延。低い電装音が発電・推力上昇時にも区別できるか、緊急通知と機器警報が混同しないか、ACK後の表示、音量、出音のタイミングを確認する。
