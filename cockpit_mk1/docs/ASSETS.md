# 仮素材と利用条件

| ファイル | 作り方・差し替え |
|---|---|
| `apps/cockpit_mk1/assets/tern.glb` | `tools/airframe.py` を Blender のバックグラウンドで実行。中央ポッド、左右機器、4 基の鉛直ノズル、フィン、ルーバーを作成。変換前 720 面、6 材質。原点は剛体中心、1 単位 1 m。脚と推進表示は Godot 側 |
| `apps/cockpit_mk1/assets/audio/*.wav` | `tools/sounds.py` と `config/audio_profile.json` で生成する48 kHzモノラル PCM16 の20種類。[音響実装記録](AUDIO_IMPLEMENTATION_REPORT.md)を参照。旧24 kHzの9種は比較用に保持し、ゲームからは参照しない |
| 試験場と内装 | 試験場は `scripts/range_art.gd` の基本形状と MultiMesh。内装は `scenes/cockpit.tscn` の配置と `scripts/ui/cockpit.gd` の基本形状。HUD は `scripts/ui/panel.gd`、MFD は `scripts/ui/mfd.gd` と `scripts/ui/mfd_pages.gd` |

着陸施設の PBR 素材は tools/facility_surfaces.py で再生成できる。画像と再生成手順は [着陸施設の美術](FACILITY_ART.md) を参照。

初期デザインは TERN の仮称、アイボリーと濃紺の外装、橙の視認帯、青緑の計器色。参考画像が揃ったら外形、窓枠、パネルを別々に見直す。ベイクテクスチャ、汚し、最終ライティングは未制作。

本プロジェクト用の手続き生成素材。既存作品のモデル、音源、画像、配布フォントは含まない。生成物に第三者の素材ライセンス条件は追加していない。本プロジェクトの外部配布ライセンスは所有者が決定する。フォントは OS の Bahnschrift、游ゴシック、メイリオ等を参照。フォントファイルを同梱しない。Godot と Blender の本体も配布物に含めない。エンジンを含む配布時は [Godot のライセンス表記](https://godotengine.org/license/) を確認する。
