# 起動・復旧と自宅への引き継ぎ

## 移行するもの

`cockpit_mk1` を独立したゲームのルートにする。上の階層や既存 COMMONS への参照はない。ソース移行用の ZIP にはゲーム、生成済み素材、PowerShell、生成コード、テスト、資料と検査の抜粋を含めた。実行ファイル、PC 固有の設定、エディタキャッシュ、プレイ記録は含めない。追加パッケージや恒久 PATH 変更は不要。

| 用途 | 開発機で確認した構成 |
|---|---|
| OS・CPU・GPU | Windows 11 Pro 25H2 build 26200、Core i5-1345U、OS から見える物理メモリ約 15.7 GiB、Intel Iris Xe 31.0.101.4255 |
| 実行・テスト | Godot 4.8.stable.official.6b1d9928d Windows x86_64 標準版、内蔵 Jolt、GDScript |
| コマンド | PowerShell 7.7。Windows PowerShell 5.1 は実行ポリシーでスクリプトが拒否されたため未検証 |
| 外装を再生成する時だけ | Blender 4.2.1 LTS と同梱 glTF エクスポータ |
| WAV を再生成する時だけ | Python 3.11 以上の標準ライブラリ。確認版は Blender 同梱 3.11.7 |
| 配布用 EXE の生成時だけ | Godot 4.8.stable と同じ版の Windows x86_64 エクスポートテンプレート |

## PC ごとの設定

PowerShell でこのファイルのあるディレクトリに移動する。設定前に Godot の配置を確認。読み取り可能な親フォルダ直下の Godot* フォルダ、ゲームルート内、C 直下の候補、PATH の順に探索する。1 台につき一度だけ実行する。

```powershell
.\tools\Setup.ps1
Get-Content .\tools.local.json
```

探索できない場合は既存の実行ファイルを直接指定する。次は Windows の一例。パスが変わる場合はローカルだけで調整する。`-Force` は以前の設定を置き換える。

```powershell
.\tools\Setup.ps1 -Force `
    -Godot 'C:\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64_console.exe' `
    -Blender 'C:\Program Files\Blender Foundation\Blender 4.2\blender.exe' `
    -Python 'C:\Program Files\Blender Foundation\Blender 4.2\4.2\python\bin\python.exe'
```

- 実行ファイルの場所は `tools.local.json` だけに保存。`.gitignore` に設定済み。PC 間で共有しない。スクリプトはその場で設定を読む。標準版のコンソール EXE と通常版は同じフォルダに置く。
- 開発環境は AppData の編集が制限されているため `.\tools\Setup.ps1 -IsolatedEditor -Force` で設定済み。指定時のみ実行ファイル 2 本を `runs/editor/` にキャッシュし、Godot の `_sc_` をそこだけで使用する。元のフォルダは変更しない。自宅で通常のエディタ設定とテンプレートを使うときはこのオプションを省く。
- 開発機の `py` は Store 版 3.13 を認識するが、サンドボックスからの実行はアクセス拒否。Blender 同梱の Python を選択した。別の仮想環境や pip 操作は不要。

## 実行コマンド

| コマンド | 結果 |
|---|---|
| `.\tools\Start.ps1` | 手動飛行。初回は Godot の素材インポートを実行 |
| `.\tools\Start.ps1 -Chase` | 機体を後方から見て開始 |
| `.\tools\Start.ps1 -Preview down` | 表示確認専用シーン。day、night、left、landing、fault、facility、rear、up も指定できる |
| `.\tools\Start.ps1 -Preview facility -LegacyArt` | B パッドの比較用視点で従来美術を表示 |
| `.\tools\Start.ps1 -HD` | 1920×1080、上限 60 fps を選択。物理は 60 Hz のまま |
| `.\tools\Start.ps1 -Editor` | Godot エディタで開く |
| `.\tools\Start.ps1 -Smoke` | 描画なしで 150 フレーム起動し、通常の記録経路を通って終了 |
| `.\tools\Start.ps1 -Fault pump` | 冷却劣化の固定試験。ほかに supply、sensor、gear がある |
| `.\tools\Build-Assets.ps1` | GLB、WAV、着陸施設のマップを生成して再インポート。生成物への手編集は上書きされる |
| `.\tools\Build-Assets.ps1 -FacilityOnly` | 施設の PBR マップだけを再生成・インポート |
| `.\tools\Measure-Graphics.ps1` | 固定視点で FPS・フレーム時間・GPU メモリを採取。操作は [計測手順](docs/GRAPHICS_BENCHMARK.md) を参照 |
| `.\tools\Test-Headless.ps1` | インポート、起動、Godot 内の自動試験。失敗時は終了エラー |
| `.\tools\Test-Headless.ps1 -SkipImport` | 素材インポート済みの場合の再検査 |
| `.\tools\Export.ps1 -PackOnly` | `build/Tern.pck` の生成とヘッドレス起動。エディタ本体で実行可能 |
| `.\tools\Export.ps1` | テンプレートがあれば `build/Tern.exe` と同名の PCK を生成。配布時には両方必要 |

生成した PCK を Godot で実行する場合は次のコマンドを使う。ソースから起動する場合は PCK 不要。

```powershell
$local = Get-Content .\tools.local.json -Raw -Encoding UTF8 | ConvertFrom-Json
& $local.godot --main-pack "$PWD\build\Tern.pck"
```

## ローカル LLM を使った開発

自宅 PC では LM Studio で `qwen4-35b-a3b` をロードし、`http://127.0.0.1:1234` で API サーバーを起動する。ユーザーの Codex 設定 (`~/.codex/config.toml`) は以下の Windows サンドボックス設定で動作確認済み。

```toml
[windows]
sandbox = "elevated"

[features]
prefer_mxc = true
```

このフォルダで PowerShell 7 を開き、開発用のローカル Codex を起動する。

```powershell
codex --oss --local-provider lmstudio -m qwen4-35b-a3b --sandbox workspace-write
```

Python からの接続試験は、リポジトリ直下に構築済みの venv を使う。

```powershell
& ..\.venv\Scripts\python.exe .\tools\check_local_llm.py --model qwen4-35b-a3b --timeout 120
```

API の実推論と、ローカル Codex からの具体的なファイル修正指示・テスト実行に成功。自律的な複数段階の修正ではパッチ形式エラーや応答中断が発生したため、短いタスクを対象にする。ゲーム内チャットと Python の機体 API は MK4・MK5 で実装する予定。実機での検査ログは `runs/setup/SETUP_REPORT.md` を参照。

## ログと復旧

- ソース起動では `runs/player/` に設定 `settings.cfg`、`sortie-*.jsonl`、F12 の PNG を保存。配布版は `user://`（通常は `%APPDATA%\CockpitMk1`）。再起動は必ず冷間停止から。Esc の「再開・設定保存」で音量、感度、デッドゾーン、視野角、解像度、全画面を保存する。
- フライト記録は 1 回約 8 MiB、直近 6 回まで。必要な分は別の名前で退避する。UTC、シミュレーション秒、機体構成、計器 2 Hz、スイッチの受付・拒否、警報変化、目的地への着陸、約 5 秒ごとの描画フレーム間隔の分位点、終了時の観測を残す。ヘッドレス固定刻みの値は性能指標にしない。
- `runs/import.log`、`smoke.log`、`tests.log`、`flight.log`、`export.log` は各実行で更新。実行時の `SCRIPT ERROR` と通常の `ERROR` は失敗扱い。隔離エディタだけ、ドライブ種別の取得、エディタのスナップショット保存先、ヘッドレスのエディタ内画像表示に由来する既知の診断をログに残し、続行する。インポート後の起動・機体・音源は別途検査する。隔離環境の画面描画時にシェーダーキャッシュの保存先が開けない場合は、キャッシュなしで続行しログに記録する。
- インポート済みファイルが壊れたら `.\tools\Test-Headless.ps1` を再実行する。裸の Godot で開く場合は `apps/cockpit_mk1/project.godot` を選ぶ。PowerShell の実行がローカルポリシーで制限された場合もエディタで開いて F5 で起動できる。
- EXE が作れない場合はエディタのエクスポートテンプレート管理で版を照合する。開発機の隔離先には 4.8.stable の Windows テンプレートがない。既存のテンプレートを使える自宅 PC で再試行する。購入・再インストール・ネット経由の自動取得は行わない。

## 参照

[Godot のコマンドライン](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html) ・ [ポータブル設定](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html) ・ [Jolt](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html) ・ [RigidBody3D](https://docs.godotengine.org/en/stable/classes/class_rigidbody3d.html)
