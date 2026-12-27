# TERN Mk.I 沿岸基地

![基地上空の夕景](av/sunfield-coast.png)

PAD A を基準に、北に PAD B と格納庫、西に燃料タンクとレーダードーム、東に管制塔と海岸を置いた。東へ飛ぶと浜と浅瀬を越えて沖の島が見える。西と北は尾根が続く。基地周辺から山へ向かうと地表が急に高くなる。ALT HOLD は昇降能力の範囲で対地高度を保つ機能で、進路上の地形や障害物は回避しない。

## 操縦せずに見る

cockpit_mk1 で PowerShell 7 を開き、次のいずれかを実行する。

~~~powershell
.\tools\Start.ps1 -Preview coast -HD
.\tools\Start.ps1 -Preview headland -HD
.\tools\Start.ps1 -Preview ridge -HD
.\tools\Start.ps1 -Preview offshore -HD -Dusk
~~~

4つの景観プレビューでは初期状態で操縦席を隠す。F6 で操縦席と HUD の表示を切り替える。V は外界の照明、B は電子表示の配色、右短押しは見回し、F12 は保存。通常飛行は `.\tools\Start.ps1 -HD`。Esc で外界の照明を選択できる。

| 視点 | 昼 | 夕方・夜間など |
|---|---|---|
| 基地上空 | [coast](av/field-coast.png) | [夕方](av/sunfield-coast.png) |
| 海岸・山側 | [headland](av/field-headland.png) · [ridge](av/field-ridge.png) | |
| 島と浅瀬 | [offshore](av/field-offshore.png) | [夕方](av/sunfield-offshore.png) |
| 操縦席 | [変更前](av/hd720-day.png) · [変更後](av/field-day.png) · [地上](av/field-ground.png) | [夕方](av/sunfield-day.png) · [夜](av/field-night.png) · [IR](av/field-ir.png) |

正面の比較は 1280×720 で、カメラ、機体姿勢、観測データの一致を各 PNG と同名の JSON で確認した。夕方の基地上空と沖合は 1920×1080。

## 地形と描画

- 地形範囲は 4,096 m 四方。4 m 間隔の標高を 1,025×1,025 点記録した。最高点は滑走路から約352 m。GPU の頂点変位、Jolt の衝突判定、脚の展開余裕、AGL の計測に同じデータを使う。舗装と地面の重なりを避けるため土の描画面を4.5 cm下げた。
- 針葉樹169,918本を256 mごとの区画にまとめ、遠距離では樹冠を縮小して地表の植生色に移行する。木と浜の小石は景観用で個別の衝突判定を持たない。地形、格納庫、燃料タンク、レーダードーム、倉庫、コンテナ、外周柵には衝突判定がある。
- 海面は滑走路の6 m下。水深で浅瀬と沖の色を変え、岸の白波、風波、太陽と沿岸地形の反射をシェーダーで近似する。接触は一定高さの平面で、浮力、波による機体の揺れ、浸水は扱わない。
- 4倍 MSAA、太陽光の4分割シャドウ、雲、距離に応じた霞、時刻別の色と誘導灯を使用。生成済み素材を同梱している。再生成する場合は tools.local.json の Python と NumPy で tools/coast.py を実行し、Godot で再インポートする。survey.png の RG に標高を格納しているため、非可逆圧縮やアルファ境界の補正を行わない。

## 動作確認

Godot 4.8、OpenGL Compatibility、RTX 4070、1920×1080 ウィンドウ、論理座標 1280×720。VSync オフ、60 FPS上限、5秒の準備後に各10秒間の固定プレビューを測定。VRAM は Windows のプロセス別専用 GPU メモリのサンプル最大値。飛行中の全条件での最低 FPS は未計測。

| 視点 | 平均 FPS | p95 フレーム時間 | 専用 VRAM | 描画呼び出し最終フレーム |
|---|---:|---:|---:|---:|
| [操縦席](av/field-day-frames.json) | 60.00 | 16.701 ms | [212.83 MiB](av/field-day.csv) | 377 |
| [基地上空](av/field-coast-frames.json) | 60.00 | 16.709 ms | [210.82 MiB](av/field-coast.csv) | 289 |

[回帰試験139件](av/field-regression.txt)と[地形・設備・プレビューの試験](av/field-tests.txt)が合格。535地点で地形または海面の衝突位置と高度計算の最大差は0.16 mm。両パッド、山、海で脚下10 mのAGL表示、設備5か所の衝突、F6、V、Jによる表示切替と復元も確認した。

~~~powershell
.\tools\Test-Headless.ps1
.\tools\Compare-AV.ps1 -Label field -Views day,coast -Seconds 10 -Extra '--cap60'
~~~
