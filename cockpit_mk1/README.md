# TERN　｜　COCKPIT Mk.I

## TERN Mk.II　Phase 1〜3

既定は Mk.I。Mk.II は [Start-Mk2.cmd](Start-Mk2.cmd) で起動。自動デモは `.\Start-Mk2.cmd demo`。Godotでは scenes/mk2.tscn を選択する。

[操縦ガイド](docs/MK2_FLIGHT_MANUAL.md) · [試験結果・画像・性能](docs/MK2_VERIFICATION.md) · [共通機械モデル](docs/MK2_MACHINE_ARCHITECTURE.md) · [エネルギー](docs/MK2_ENERGY_MODEL.md) · [外装と脚](docs/MK2_ASSETS.md)

## D-07 対機訓練

通常起動後、1 で給電して F5 を押すと、敵機が基地上空を移動しながら小型ミサイルとビームを撃ちます。Xbox では RT で射撃、LT で武器切替。中央 MFD の TRAIN からも開始できます。[操作と画面](docs/AR_TRAINING.md)

## ビームの部位破壊プレビュー

~~~powershell
.\tools\Start.ps1 -Preview beam -HD -Dusk -Sound -Chase
~~~

操縦なしで、コアの溶融から機能停止、撃墜までを 0.25 倍速で繰り返します。F3 で一人称と三人称を切り替え、S で速度変更、Space で停止、ピリオドでコマ送り。1 ～ 7 で命中部位を選べます。[操作方法・画像・検証結果](docs/BEAM.md)

## 沿岸基地

[基地と海岸の画像・性能測定](docs/COAST.md) を参照。通常起動で新フィールドを飛行できます。景観を確認する場合は、このフォルダで次のいずれかを実行します。

~~~powershell
.\tools\Start.ps1 -Preview coast -HD
.\tools\Start.ps1 -Preview offshore -HD -Dusk
~~~

基地上空は `coast`、海岸は `headland`、山側は `ridge`、沖合は `offshore`。プレビュー中は F6 で操縦席の表示を切り替え、V で外界の照明を変更できます。

## 表示と音の評価

[比較スライダー](docs/av/index.html) · [表示と性能](docs/VISUAL_IMPLEMENTATION_REPORT.md) · [音響](docs/AUDIO_IMPLEMENTATION_REPORT.md)

この README のあるディレクトリで、PowerShell からそれぞれ起動できます。

```powershell
.\tools\Start.ps1 -Preview ground -HD -Sound
.\tools\Start.ps1 -Preview loft -HD -Sound
.\tools\Start.ps1 -Preview audio
```

`loft` では地上発射、上昇、降下、再装填を操縦なしで繰り返し確認できます。`audio` の BURST で機銃を約1秒間試聴できます。

プレビューは V で外界、B で HUD、P で給電、J で脚故障、M で警報確認、F2 で下方、F12 で保存。Esc で設定。飛行中は MAIN の DISPLAY で GRID、座標ラベル COORD、IR を個別に変更できます。


二つのパッドを結ぶ、架空の単座飛行艇の手動試験版。既存 COMMONS、ネットワーク、LLM は不要。ゲームは冷間停止から始まる。機体と音は差し替えを想定した仮素材。

## 最短起動

この README があるフォルダで PowerShell 7 を開く。開発機では設定済みなので次の 1 行で起動する。

```powershell
.\tools\Start.ps1
```

開発機の Windows PowerShell 5.1 ではスクリプトが実行ポリシーで拒否された。設定を変えずに飛ぶ場合は Godot で [project.godot](apps/cockpit_mk1/project.godot) を開き F5。または設定済みの開発機で次を実行する。

```powershell
$engine = (Get-Content .\tools.local.json -Raw -Encoding UTF8 | ConvertFrom-Json).godot
& $engine --path .\apps\cockpit_mk1
```

自宅 PC では最初だけ Godot 4.8 の既存のコンソール版を指定する。自動探索できる配置なら `-Godot` は省略できる。生成済みの GLB と WAV が入っているので飛行だけなら Blender と Python は不要。

```powershell
.\tools\Setup.ps1 -Godot 'C:\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64_console.exe'
.\tools\Test-Headless.ps1
.\tools\Start.ps1
```

## 最初の 1 往復

1. `1` でバッテリー、`2` で発電機。約 2.6 秒後に ONLINE を確認。`3` 主母線、`4` 冷却 AUTO、ポンプの FLOW が出てから `5` で ARM。F2 で下方を向き、独立した BATT スイッチと左 MFD の ELEC・PROP、右 MFD の THERMAL からも操作できる。
2. `Space` を約 2 秒押し、離して昇降率が落ち着いたら `H`。B パッドは正面 160 m。初回は脚を出したままでよい。
3. `W` で前進。十分に加速した場合は残り約 40〜45 m を目安に離す。必要なら短く `WASD` で修正。HUD 上の PAD B マーカーを目安に、SPD がほぼゼロになるまで待つ。
4. 脚が DOWN であることを確認し `C` で降下。高度保持は自動解除される。FEET が 3 / 3 になり GROUND と出たら離す。LANDINGS が 1 になれば B に到着。
5. 続けて再離陸すると A が目標になる。終了する場合は `5 → 3 → 2 → 1` で電源を切り、`Esc` から終了。

右短押しで上下・後方を見回すモードに切り替え、右長押し中は MFD を操作できる。`F1` で正面、`F2` で MFD、`F3` で機外、`F4` で HUD ページを切り替える。`Esc` で一時停止・設定・再試験。基本設定は Compatibility、1280×720、30 fps 上限、物理 60 Hz。

## コックピットのプレビュー

```powershell
.\tools\Start.ps1 -Preview day
.\tools\Start.ps1 -Preview down
```

昼・夜・下方・左90°・着陸・異常を確認できる。操作と各プリセットは [表示ガイド](docs/COCKPIT.md) に記載。

## 着陸施設の比較

B パッド進入時の同一視点で、従来美術と更新後を確認できる。

```powershell
.\tools\Start.ps1 -Preview facility -LegacyArt
.\tools\Start.ps1 -Preview facility
```

[画面比較と素材](docs/FACILITY_ART.md) · [FPS・フレーム時間・GPU メモリの計測](docs/GRAPHICS_BENCHMARK.md)

## 球面 HUD と迎撃練習

練習する場合はバッテリー ON → `F2` → 右長押し中に中央 MFD の TRAIN → START。マウスで狙い、左ボタンまたは `F` で射撃する。 [練習ガイド](docs/AR_TRAINING.md)

## 資料

- [操縦と計器](docs/FLIGHT_MANUAL.md)　キー、パッド、着陸のコツ
- [機械系統](docs/SYSTEMS_MANUAL.md)　電力・冷却・推進・接地と故障
- [環境構築・復旧](RUNBOOK.md)　PC 移行、素材再生成、配布形式、ログ
- [検証](docs/VERIFICATION.md) と [実装記録](IMPLEMENTATION_STATUS.md)　自動試験と自宅で確認する項目
- [素材の由来](docs/ASSETS.md)　仮モデルと音源の差し替え場所

**現在の範囲**　自動試験はゲーム中の剛体と制御器を使用。人が遊んだ際の操縦感、映像、音、実パッドは自宅での確認が必要。Python API と LLM は今回の実装範囲外。
