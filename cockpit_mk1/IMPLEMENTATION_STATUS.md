# TERN / COCKPIT Mk.I 実装記録

開発機で実行したものだけを記す。対象は手動飛行版。版管理は利用者が行う。

## 2026-12-23 MK0
- 既存コードなし。単独ルートに apps/cockpit_mk1/project.godot、scenes/range.tscn、export_presets.cfg、tools/*.ps1 を作成。docs/VERIFICATION.md に判定基準を先に記載。
- Godot 4.8.stable.official.6b1d9928d のコンソール版で `--headless --path apps/cockpit_mk1 --quit-after 5` が終了 0。空シーンの起動を確認。
- Blender 4.2.1 LTS で --background --factory-startup の bpy と glTF オペレータを確認。Store 版 Python 3.13 はアクセス拒否のため、動作確認した Blender 同梱 Python 3.11.7 を音生成に使用。外部ライブラリ不要。

## MK1　剛体と可動脚
- config/tern.json、scripts/physics/、scripts/control/、scenes/range.tscn、tests/run_tests.gd を作成。Jolt で接触と回転を検査。
- tools/Test-Headless.ps1 -SkipImport で初回 8/8。上昇 7.00 m、前進 13.68 m、旋回 −50.67°、三脚支持、再離陸 4.40 m。runs/mk1.log を参照。ここでは電力制限なし。手動評価は未実施。

## MK2　機械系統
- scripts/systems/{plant,instruments}.gd、ship.gd と tests/run_tests.gd に始動・電力・熱・警報・故障と計器を追加。
- tools/Test-Headless.ps1 -SkipImport。初回 17/17、異常系追加後 33/34。試験側で電池残量への充放電の加算符号が逆だったため修正。基準と機体は変えず再試験して 34/34。runs/mk2.log。電源低下時の揚力 8849.8 N、冷却正常と劣化の差は 40 秒時点で 15.98 K。

## MK3　コックピットと仮素材
- scripts/range.gd、range_art.gd、control/bindings.gd、ui/、systems/recorder.gd、tools/airframe.py、tools/sounds.py、assets/ を追加。tools/Build-Assets.ps1 で 720 面の仮機体と WAV 9 種を生成。Blender 拡張機能キャッシュの保存にアクセス拒否あり。GLB の書き出し、Godot での読み込みは成功。
- 起動時の HUD の型推論エラー 2 か所を明示型に修正。入力・接触の統合試験 46/46、脚の警告と表示などを追加後 50/50。最後の switch.wav が再生中に試験を終了していたため、実時間での再生終了検査を追加。最終 51/51。終了時のエラーも検出するよう PowerShell の出力確認を追加。
- 試験ではボタン押下、キー入力、ポーズ、支援、脚、A から B への移動、実接触、停止を確認。物理ゲームパッドは入力割り当ての検査に限定。実際に聞こえる音・映像・人の操作感は未評価。

## MK6 の一部　配布・復旧
- tools/Start.ps1 -Smoke、tools/Test-Headless.ps1、tools/Export.ps1 -PackOnly と生成 PCK のヘッドレス起動を実行。通常のプレイ記録で configuration、panel、end を確認。README.md、RUNBOOK.md と docs/ に手順を記録した。
- Windows PowerShell 5.1 は開発機の実行ポリシーで .ps1 が拒否された。変更せず PowerShell 7.7 と Godot 直接起動で確認。隔離エディタのインポート時にはドライブ種別と user:// 等の診断が残る。詳細は RUNBOOK.md。
- tools/Export.ps1 の EXE 書き出しは隔離先の Windows x86_64 テンプレート不足で失敗。既存の別プロファイルへの導入状況は不明。追加インストールなし。自宅での確認票は docs/AT_HOME.md。
- MK4、MK5 と同時負荷の確認は今回の承認範囲外。常駐プロセス、サーバー、モデル接続、ネットワーク操作機能はゲームに含めていない。

## 2026-12-23　全天周視界・HUD・MFD
- 元の実装指示書第5章の補足として COCKPIT_MK1_HUD_SPEC.md を適用。scenes/cockpit.tscn と hud_preview.tscn、range.gd、range_art.gd、scripts/ui/ を更新。
- 眼点固定、ヨー全周、ピッチ約 ±85°。F1 で正面、F2 で下方 32°、F3 で機外。F4 は HUD モード。初期垂直 FOV 60°。MFD の解像度は中央 1024×768、左右 512×512。視界外では画面の描画更新を抑制。
- tools/Test-Headless.ps1 は 72/72 成功。実機の姿勢制御への独立性、空間クリック、遮蔽、失効、冷間復帰、既存の飛行を回帰確認。記録は docs/hud-headless-results.txt。
- Iris Xe の OpenGL 3.3 Compatibility で、1280×720 の day、night、down、left、landing、fault を短時間収録し静止画を確認。runs/hud-preview/ を参照。隔離環境ではシェーダーキャッシュを生成できない。収録値は負荷評価に使用していない。
- 1080p・実操作の視認性、動く機体での余裕、入力デバイス、フレーム時間、VRAM、ローカル LLM 同時動作は自宅 PC で評価予定。詳細は docs/COCKPIT.md と AT_HOME.md。

## 2026-12-23　着陸施設の美術と性能計測
- scenery の A/B パッド、誘導路、格納庫、標柱に PBR 材質、ノーマルとベイク AO、面取りと影を追加。遠景は色とフォグで近景に合わせた。MFD の筐体とグリップを質感調整。
- tools/Build-Assets.ps1 -FacilityOnly でマップを再生成・インポート。固定視点の比較は docs/FACILITY_ART.md と runs/facility-comparison/。
- tools/Test-Headless.ps1 -SkipImport は 74/74。旧美術・新美術の施設衝突形状の寸法と配置が一致し、従来の始動・MFD 操作・飛行・着陸が通ることを確認。docs/facility-headless-results.txt。
- Iris Xe、1280×720、固定視点、FPS 制限なし、12 秒の単体計測で従来 248.72 FPS / p95 4.53 ms、更新後 200.98 FPS / p95 6.31 ms。各 1 回。WDDM カウンターはアクセス制限で取得不可。1080p、GPU メモリと LLM 同時生成は自宅 PC の検証項目。

## 2026-12-23　球面 HUD と迎撃練習
- scripts/ui/spherical_hud.gd、panel.gd、mfd_pages.gd、sound.gd、range.gd、scripts/training_range.gd を更新。配置、姿勢、スキャン、音、操作を docs/AR_TRAINING.md にまとめた。
- tools/Test-Headless.ps1 は 90/90。後方投影、MFD による間隔と速度設定、2 段階の警告音、確定追跡、照準座標と射線の一致、2 基の迎撃、停止を検査。再生成した PCK をヘッドレス起動。
- Iris Xe の 720p 静止画で正面・後方・上方とコンソール警告の配置を確認。実際の迎撃操作と音響、1080p の可読性、AR 追加後の VRAM と LLM 同時実行時のフレーム時間は未評価。

## 2026-12-23　照準入力と迎撃練習の表現
- 右短押し・長押しを分離。既定照準と射撃、通常ポインターによるコンソール操作を、視点姿勢を保ったまま切り替える。
- 観測間隔 0.25 秒を維持し、練習目標は短い観測表示のみ。PAD A/B は世界に固定する。
- ゲーム用の慣性・有限加速、主噴射と補正噴射の表示、独立した弾丸の飛翔と到達時の判定を追加。ロックと接近警報の振幅・周期を変えた。
- tools/Test-Headless.ps1 -SkipImport は 102/102。入出力と音量差の自動検査、従来の始動・離着陸を確認。実際の操作感や警報が機械音に重なった場合の聴き分けは実機確認。
- PCK を再生成し、ヘッドレス起動を確認。Iris Xe の 720p で主噴射、補正噴射、独立した弾丸を短時間描画した。撮影時の配置は確認用。画像は runs/training-fx/effects-preview.png。

## 2026-12-23　世界座標目盛り、ロック方向、遅延表示
- 25 m 格子は位置観測が有効な間だけ表示する。東・北・高さのラベルを近い範囲に絞る。機体の平行移動で視界内の位置が変わることを試験。
- ロック源の座標を発射時まで保持して方位を表示。目標の表示は連続する観測サンプルの補間で、0.25 秒遅らせる。新しい目標は同じ枠を使っても以前の観測と混ぜない。照準は 120° ごとの二本線。
- 108 件のヘッドレス回帰、Iris Xe の 720p で表示確認。実操縦での見やすさと描画負荷は未評価。確認画像は runs/world-hud/、操作は docs/AR_TRAINING.md。

## 2026-12-23　移動目盛り、継続警告、IR
- panel.gd、spherical_hud.gd、mfd_pages.gd、training_range.gd、range.gd と cockpit_ir.gdshader を更新。飛行物理やミサイル運動、射撃判定は従来どおり。
- ヘッドレス 112/112。MFD から両表示の切り替え、左右警告の継続と消去、Y 字、観測 0.25 秒と表示 0.5 秒の分離を確認。再生成した PCK のヘッドレス起動も確認。
- Iris Xe、720p の可視光と IR 風表示の比較は runs/ir-display/。近いコンソールと HUD の配色を確認。IR は見た目用のモードで、実飛行や IR 有効時のフレーム時間・VRAM は未計測。

## ミサイルの離散表示と球面方向警告
- 練習目標の観測・表示周期を 0.2 秒に揃え、四角いマーカーは更新まで同じ世界位置を保持する。
- 二重矢印を拡大し、機体基準の球面に配置した固定位置から現在の視界の左右に表示する。各矢印は球面上の最短方向で発射元または接近中のミサイルを指す。1 基なら両方、2 基なら左右で 1 基ずつ示す。
- 自宅 PC の Godot 4.8 の検査用コピーで 113/113 件に合格。25 の視点で左右の固定位置と視界外目標への方向、0.2 秒の更新と位置保持、従来の迎撃・操縦を確認。ログは runs/setup/missile-hud-tests.log。実描画での視認性は未確認。

## ミサイル警告の画面固定
- 左右の矢印の中心を画面の固定位置に変更し、視点変更時は位置を保ちながらミサイル方向へ回転する。
- Godot 4.8 の検査用コピーで 113/113 件合格。25 の視点における位置と方向を検査。ログは runs/setup/fixed-warning-tests.log。実画面での視認性は未確認。

## 全天周 HUD 固定の警告と位置目盛り
- 警告矢印を機体基準の球面上の左右 ±32 度に固定し、矢印の形状も球面上に描画する。視点の向きに応じて画面に投影し、ミサイル方向へ回転する。
- 旧座標格子を非表示にし、東・北・対地高度の移動目盛りを表示。MFD の GRID で移動目盛りを切り替える。ミサイルの観測・マーカー更新周期は 0.1 秒。
- Godot 4.8 の検査用コピーで 113/113 件合格。ログは runs/setup/sphere-warning-final.log。実画面での視認性は未確認。

## 方向別の水平目盛り・着弾・機動性
- X メーターを機体前後 0/180 度、Y を左右 ±90 度に横向きで配置。逆向き側では目盛りの流れる方向も反転する。
- 練習ミサイルの進行経路がシーンの衝突形状に当たった場合に消去し、剛体への衝突では仮想質量 45 kg と法線方向の相対速度から接触点への力積を計算する。
- 機体質量を 1200 kg から 1000 kg へ、慣性テンソルを 750/1450/1200 kg m² へ変更。並進速度制御の応答を強め、回転の減衰を増加。既存の推力上限を維持。
- Godot 4.8 のヘッドレス試験 114/114 合格。ミサイル衝突で実際に機体の速度が変化する試験を追加。ログは runs/setup/impact-final.log。実操縦感は未評価。

## 2026-12-26　TERN Mk.II / Phase 1〜3

[改訂2](../TERN_MK2_PHASE1_3_SPEC_REV2.md) を採用。既定のMk.Iと別に [Mk.II](docs/MK2_FLIGHT_MANUAL.md) を選択可能。共通部品・有限推力・電力収支・固定SFS試験・二脚支持の限定L3まで実装。Mk.Iの139件、ビーム88件、沿岸535地点を再確認。[検証書](docs/MK2_VERIFICATION.md)に実測値、画像、未評価範囲を記載。以降のPhaseは未着手。

## TERN Mk.II　SFS先行 REV3

[REV3](../TERN_MK2_SFS_FIRST_SPEC_REV3.md) を正規仕様として旧版を置換。SFS単体、12 t固定荷重、実MSとの地上固定・操作権限・空中離脱を試験。旧MSを残し、跳躍型を別シーンで追加。[検証記録](docs/SFS_VERIFICATION.md)。G6の手動評価と調整は未完了。Phase 4保留、Phase 6削除。FIELD、外部API、ローカルLLM連携は今回の範囲外。

### REV3　跳躍とホバーの操縦調整

- [MS](docs/MK2_FLIGHT_MANUAL.md) は地上の姿勢噴射と平行移動を禁止。両足で支持してから1回の跳躍を許可し、降下中は推力上限を共有して再上昇を抑止。
- [SFS](docs/SFS_FLIGHT_MANUAL.md) は低速並進と巡航スロットルを分離。RT / LT は増減。正常時のホバーと全開水平巡航を発電で維持。沿岸で全開からホバーに復帰する fast を追加。[入力・機械・描画の検証](docs/SFS_VERIFICATION.md) を参照。

### REV3　高速飛行の横滑りと前後の着地安定性

- [SFS](docs/SFS_VERIFICATION.md) は対気速度依存の横力、尾部モーメント、バンク旋回補助を追加。V/Sの役割と手動揚力を区別し、HUDの速度記号を機体座標で統一。Start-SFS.cmd turn で海上旋回を確認できる。
- [MS](docs/MK2_VERIFICATION.md) はつま先と踵を延長し、足裏・重心・支持面・甲板上の固定点を再調整。前後6条件で動力なしの両足支持を確認。歩行と完全転倒からの起立は含まない。

### MS 四脚化・STAND・連続跳躍

MSを四脚に再設計し、脚ごとの着地予測と荷重分配を実装。Start-Mk2.cmd demo で連続跳躍、Start-SFS.cmd dock-demo で四点固定から空中離脱まで再生。[試験と設定](docs/MK2_VERIFICATION.md)・[操縦ガイド](docs/MK2_FLIGHT_MANUAL.md)。
