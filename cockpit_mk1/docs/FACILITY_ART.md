# 着陸施設の美術

A/B パッド、誘導路、近接格納庫と標柱を工業施設として描き直した。目地のあるコンクリート、摩耗したアスファルト、金属の外装パネル、締固めた地面の 4 材質を使う。背景は低彩度の地表色と距離フォグに合わせた。着陸誘導のシアンと標柱のアンバー、HUD の配色と情報配置は従来どおり。

## 開発機での画面比較

Godot 4.8 Compatibility、Intel Iris Xe、1280×720。B パッド進入時の固定視点、機体姿勢、計器値を共通にした。

| 従来 | 更新後 |
|---|---|
| [従来の着陸施設](../runs/facility-comparison/facility-legacy.png) | [更新後の着陸施設](../runs/facility-comparison/facility-industrial.png) |

[MFD を見下ろした更新後の画面](../runs/facility-comparison/down-industrial.png)

~~~powershell
.\tools\Start.ps1 -Preview facility -LegacyArt
.\tools\Start.ps1 -Preview facility
.\tools\Start.ps1 -Preview down
~~~

プレビューの F12 で PNG を保存できる。通常起動では更新後の美術を使う。-LegacyArt は従来の画面と比較する場合に指定する。

## 素材と描画

- tools/facility_surfaces.py が各材質のアルベド、接空間ノーマル、ORM を 512×512 で生成する。ORM の R は高さ場の八方向で事前計算した微細な凹凸の AO、G は粗さ、B は金属性。建物と標柱の接地影は日照で描く。
- Godot の StandardMaterial3D と基本形状を使う。近景の角を面取りし、同じ材質を区画単位で結合する。12 枚のテクスチャにミップマップと VRAM 圧縮の設定を同梱する。素材は Python 標準ライブラリで再生成できる。
- 指向性ライトは 1 灯。影は 2 分割、最大距離は 148 m。遠景は非投影とし、フォグで遠近を見せる。Compatibility の単一の 3D ビューと 2D MFD を使用する。
- 既存の機体固定 MFD 3 面ではベゼル、支持部、グリップを面取りし、低光沢の金属材を付けた。画面の位置、ヒット判定の外形、ページ、機器操作は従来どおり。
- 格納庫の扉、外装の補強、目地、排水蓋は外観用。支持脚が触れるパッドや標柱・建物の当たり判定は従来の形状と位置を使用する。

~~~powershell
.\tools\Build-Assets.ps1 -FacilityOnly
~~~

[同一視点の性能計測手順](GRAPHICS_BENCHMARK.md)
