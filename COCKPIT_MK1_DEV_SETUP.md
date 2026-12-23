# COCKPIT Mk.I — 自宅PC開発環境の構築・引継ぎ指示書

- 版: 1.0 / 2026-12-23
- 用途: Codexのローカル実行に渡すセットアップ指示。実装やインストールを実施済みとする報告ではない。
- 対象: 個人所有PC（RTX 4070 12 GB、RAM 32 GB、Ryzen 7 5700系。実機で再確認）。Windowsネイティブを第一候補とし、Linuxで作業する場合はそのOSの既存環境に合わせる。
- 前提資料: `COMMONS_MK1_CODEX_IMPLEMENTATION.md`。存在すれば参照する。ただし独立リポジトリ化と開発順は本書を優先する。

## 0. Codexへの依頼と優先順位

このMDを読み、自宅PC上で開発ツールを確認し、不足分を導入する手順、再現可能な起動スクリプト、環境検査、最小の動作検証まで実施すること。既にゲーム実装がある場合はそれを利用し、セットアップのために作り直さない。

目標は「Godotでゲームを起動・修正できる」「BlenderをCLIから動かせる」「Python SDKを専用venvで実行できる」「ローカルLLMとの接続を確認できる」の四つ。ゲーム本体の完成度とは別に記録する。

- **COCKPITは既存COMMONSから独立したGitリポジトリとする。** 既存COMMONSのソース、DB、venv、設定、モデル接続に依存しない。旧実装MD中の統合・再利用指示は適用しない。
- 最優先はLLMなしで手動飛行・離着陸・機器操作を楽しめるゲーム。Python APIとLLMチャットは第二段階。LLMの接続失敗は手動ゲームを妨げないこと。
- 今回の環境構築にSFS、戦闘、マニピュレータ、人格B、音声対話、実機制御を含めない。
- 既にインストール済みのツール・モデルを優先し、無条件に最新版へ更新しない。社内環境から認証情報や設定をコピーしない。
- ファイルへの変更はプロジェクト内を基本とする。ユーザー領域へのインストールやネットワーク許可が必要なら、対象・理由・取得元を示して承認を得る。権限不足を回避するためにサンドボックス、EDR、ファイアウォール、OSの保護機能を無効にしない。
- 有料サービスの契約、追加ハード購入、無断の大量モデル取得、外部へのpush・公開、ユーザー設定の上書きを行わない。
- 作業中断時にも残せるスクリプトと検査結果を作る。未実施のインストールや試験を完了扱いしない。

### 0.1 最初の起動

ユーザーはChatGPTデスクトップのCodexでCOCKPITのルートを開き、**Local（This computer）**で新規タスクを開始する。CLIでもよい。Cloud環境のインストールは自宅PCには反映されない。アカウントへのログイン、個別の承認、必要なGUIインストーラー操作はユーザーに求めてよい。

空の開発フォルダの場合は最小スモークテストのみ作る。別の実装が後から届くことを前提に、勝手にゲーム全体を実装し始めない。

## 1. 社内側・自宅側の分業（許可がある場合のみ）

社内のBusiness契約・PCで個人開発を行えるか、成果物の社外移転や個人Gitへの同期が許可されているかは、事前にユーザーが社内規程・権限を確認する。許可が確認できない場合は社内環境を使わず個人環境で作業する。社内ソース、認証情報、研究データ、設定、プロキシ/PAC、社内Gitリポジトリを個人プロジェクトへ混入させない。契約の使用枠や費用を迂回する運用にしない。

| 作業 | 開発側（GPUなし可） | 自宅PC |
|---|---|---|
| Codexクラウドモデルによる実装 | 可 | 可 |
| GDScript/Pythonの単体試験・Godot headless | 可 | 可 |
| Blenderの単純な形状生成、glTF出力 | バックグラウンド動作が可能なら可 | 可 |
| テクスチャベイク・レンダリング | CPU対応の範囲のみ。実行可否を確認 | GPU/CPUで実測 |
| Windows向けGodot export | 適合するエディタ・テンプレートがあれば可 | 可 |
| 操縦感、視覚、音響、フレーム時間 | 未確認として引き継ぐ | 実機で確認 |
| 実LLMおよび描画との同時実行 | fakeで接続試験 | RTX 4070で実測 |

開発側のCodexはリモート推論であっても、Localモードのコマンドは開発PC上で実行される。GPUのない開発PCでクラウド推論を使うことと、Codex Cloud環境へ作業を移すことを混同しない。

### 1.1 配布・引継ぎ

承認されたGitリポジトリを正本とし、コミットIDと環境・検査情報を一緒に渡す。Git同期が許可されない場合は、許可された方法でソースZIPを受け渡す。実行版ZIPは便宜上別途作る。

- ソース: GDScript、Python、Godotのシーン、元アセットまたは生成スクリプト、GLB/テクスチャ/音、依存定義、`export_presets.cfg`（秘密なし）、実装仕様、テスト。
- 実行版: Godotの対象OS向け実行ファイルとPCKなど実行に必要な全同梱物。Python SDK・LLM連携の依存物は別途明記。ゲームのみは単独起動可能にする。
- 除外: `.godot/`、`.venv/`、モデル重み、秘密、認証トークン、個人・組織のCodexホーム、キャッシュ、開発PCの絶対パス、不要な参照動画や未許諾素材。
- `HANDOFF.md` にコミット、OS、Godot/Blender/Pythonの版、起動方法、試験コマンド、成功した項目、GPUなしのため未確認の項目を記す。

Git LFSなど外部管理の素材を使う場合は、実ファイルが引き継がれることを確認し、ポインタのみで動くと仮定しない。

## 2. H0 — 自宅環境の棚卸し

インストール前にOS、CPU、RAM、GPU、ドライバ、空きストレージ、利用中のモデル・推論サーバー、開発ツールを確認する。バイナリの場所は絶対パスを含めてローカル記録へ残し、他PCと共有する設定には埋め込まない。

Windows PowerShellの確認例（未導入コマンドの失敗は記録し、先へ進む）:

```powershell
Get-Command git, python, py, node, npm, codex, godot, blender, lms, nvidia-smi -ErrorAction SilentlyContinue
Get-CimInstance Win32_Processor | Select-Object Name
Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,TotalVisibleMemorySize,FreePhysicalMemory
Get-PSDrive -PSProvider FileSystem
nvidia-smi
git --version
py -0p
node --version
npm --version
codex --version
```

GodotやBlenderがPATHにない場合はユーザーの既存インストール先・公式配布を確認し、無関係なフォルダを全探索しない。Linuxでは `command -v`、`uname -a`、`lscpu`、`free -h`、`df -h` 等で同等の確認を行う。Windowsのゲーム本体とLinux/WSLの開発を混ぜる場合は、パス・ポート・依存・実行環境の違いを明示する。最初は一つのOSで全ツールを揃える。

保存先: `runs/setup/environment.json` と `runs/setup/SETUP_REPORT.md`。アカウント、ユーザー名、ホスト名、トークンなど不要な識別情報は共有レポートに含めない。

## 3. H1 — ツール導入・固定

| ツール | 方針 |
|---|---|
| Git | 既存を利用。不足時のみ公式インストーラー等 |
| Godot | ゲーム実装が指定するGodot 4系安定版、Jolt対応確認。初期rendererはCompatibility、Mobileは後で比較 |
| Godot export templates | 必要時のみ、エディタと完全に対応する版を公式配布から導入 |
| Blender | 既存の対応版を優先。なければ安定版/LTSを公式配布から導入。アドオンは不要 |
| Python | SDKが指定する版を優先。未指定なら3.12系を候補にし、プロジェクト専用 `.venv` |
| Codex | 既に利用中のデスクトップ版は維持。CLI未導入時のみ公式手順で追加 |
| Node.js/npm | Codex CLIの導入方式が必要とする場合だけ、対応するLTS |
| LM Studio | 既存の動作済み環境を維持。`lms` CLIが使えるか確認 |
| FFmpeg | 参照素材を扱うときのみ。環境の必須条件にしない |

Windowsではwingetが利用可能なら `winget search <製品名>` で正確なID、発行元、版、取得元を確認した上で個別導入する。見つからない場合は公式サイトのポータブル版/インストーラーを用いる。インストール先は明示し、他のプロジェクトを壊さない。GUIインストーラー、管理者承認、ライセンス承認を勝手に完了としない。

Codex CLIの導入例（Node/npmが適切に用意され、必要と承認された場合）:

```powershell
npm install -g @openai/codex
codex --version
codex --help
```

実際に導入したバージョンと導入方法を記録し、以後の再構築は同じ版から試す。既存の `~/.codex/config.toml` を全面上書きしない。設定変更が必要なら差分を提示する。

## 4. H2 — プロジェクト内スクリプトと設定

既存のディレクトリ構成を優先する。新規の場合の目安:

```text
cockpit/
  AGENTS.md
  docs/
    COMMONS_MK1_CODEX_IMPLEMENTATION.md
    COCKPIT_MK1_DEV_SETUP.md
    UI_SPEC.md
    HANDOFF.md
  game/                   # project.godot、scenes、scripts、assets、tests
  python_sdk/             # SDK、bridge、推論接続、fake backend
  tools/
    setup.ps1
    check_env.ps1
    run_game.ps1
    build_assets.ps1
    test.ps1
    export_game.ps1
    start_local_llm.ps1    # 必要時のみ
    build_assets.py       # Blender内Pythonとして動作
  config/
    local.example.json
  runs/                   # Git対象外
```

`game/` と `python_sdk/` は仮のパス。旧実装MDに基づき `apps/cockpit_mk1/` 等が実在するならそれを使う。ただし `commons` パッケージや別リポジトリへの依存は削除する。実際のファイル名・CLIに合わせてスクリプトを実装し、存在しないテストやエントリポイントを呼ばない。

設定は `config/local.example.json` を共有し、ローカルの実ファイル `config/local.json` をGit対象外にする。Godot/Blenderの実行ファイル、Python、ゲームディレクトリ、ポート、モデルID等の値を検査する。秘密は含めない。PATHと明示設定のどちらを優先したか記録する。

各スクリプトはプロジェクト内のパスを自分の位置から解決し、空白を含むパスを適切に引用する。異常終了を戻り値とログへ反映し、再実行でユーザーの素材・設定を消さない。ネット不要な検査とインストール/ダウンロードを分ける。Linuxで運用するなら同等のシェルスクリプトを作る。

### 4.1 Python venv

Pythonの版を検査してから、既存 `.venv` が適切なら利用する。新規Windows環境の例:

```powershell
py -3.12 -m venv .venv
& .\.venv\Scripts\python.exe -m pip --version
```

依存は実装リポジトリの `pyproject.toml` や固定済みrequirementsに従う。依存がまだない場合は勝手に大規模なライブラリを追加せず、SDKに必要なものだけ定義する。Blenderの `bpy` はBlender同梱Pythonで動かし、通常のvenvに導入することを必須にしない。

### 4.2 Codexデスクトップのローカル環境

利用可能ならプロジェクトのLocal environmentへ起動・テスト・素材生成のActionsを登録する。Worktree用setup scriptはプロジェクト依存の復元に限定する。毎worktreeでGodot/Blenderを再インストールしたりモデルを再取得したりしない。自動生成設定を共有する場合は秘密や個人の絶対パスが含まれないことを確認する。

## 5. H3 — Godotの動作確認

エディタ本体の実行ファイルを取得済みの実パスに合わせる。以下では `$Godot` をその絶対パス、`$Project` を `project.godot` のあるディレクトリとする。

```powershell
& $Godot --version
& $Godot --headless --path $Project --import
& $Godot --headless --path $Project --quit-after 120
& $Godot --path $Project --editor
```

最後のGUI起動はユーザーが画面を確認する。`--quit-after` はスモークテストであり、ゲームの正しさを保証しない。エンジンの終了コードだけでなく、ログのエラーも検査する。ゲーム実装が存在しなければ、別の検査用最小プロジェクトに床・カメラ・基本メッシュを作り、対象ゲームへの不要な上書きを避ける。

Godot本体だけでゲームが起動すること。LLM、Pythonサーバー、Blenderを停止した状態でも手動操縦へ入れることはゲーム実装後に確認する。GPUなし開発側ではヘッドレス検査までを記録する。ヘッドレスで描画・音響・操縦感を確認したと主張しない。

## 6. H4 — BlenderとCodexの連携

**初期段階はMCPや専用Blenderプラグインを使用しない。** CodexがPythonスクリプトを作成し、Blenderのコマンドラインを実行してGLBを生成する方式を標準とする。

`$Blender` は実行ファイルの絶対パス。最小スクリプトを `tools/smoke_blender.py` に作成し、既定シーンを初期化して簡単なテストメッシュを作り、GLBを書き出す。生成先は `runs/setup/` 等の専用ディレクトリ。既存の本番素材を上書きしない。

```powershell
& $Blender --version
& $Blender --background --factory-startup --python-exit-code 1 --python tools/smoke_blender.py
```

実在する出力ファイルと終了コード、GLBの読み込みを検査する。BlenderのGLBをGodot側でインポートし、尺度・座標・法線・マテリアル・UVを必要に応じて確認する。生成ログとスクリプト、版を残す。

本番の `build_assets.py` は機体外装・コックピット・スイッチ・パネル等の生成に使う。素材制作時にテクスチャや法線等へベイクし、プレイ時にBlenderを起動しない。背景モードで動く処理でもGPUを要求する機能はあり、CPUだけで全ベイク・描画できるとは仮定しない。完成素材のGUI確認は自宅PCで行う。

作品やYouTubeの素材を参照する際は、利用が許された画像/動画から少数の静止画と自作の仕様を作る。作品の音源・モデル・テクスチャの無断複製や配布を実装の前提にしない。

## 7. H5 — ローカルLLMとCodexの接続（任意）

ローカルLLMには二つの使い方がある。どちらもゲームの手動飛行の必須条件にしない。

1. **開発用**: Codex CLIがLM Studioを推論プロバイダとして使う。開発エージェントの道具呼出しと長文脈が必要。
2. **ゲーム用**: Python SDK/bridgeがLM Studioへ短い会話・道具要求を送る。ゲームAPIだけに権限を絞る。開発Codexそのものを機上に組み込まない。

LM StudioのAPIをlocalhostだけで開始する。既にサーバーが動作中ならポートとモデルを確認して再利用し、無関係なプロセスを停止しない。

```powershell
lms ls
lms ps
lms server status
lms server start --port 1234 --bind 127.0.0.1
Invoke-RestMethod http://127.0.0.1:1234/v1/models
```

`lms` が使えない版ではLM StudioのDeveloper画面で開始し、同じ疎通を行う。認証が有効なら既存設定に従う。APIトークンをスクリプトに平文で埋め込まない。

モデル選択は既存ダウンロード済みモデルを優先。以前の14B量子化モデルは4k文脈で約10 GiB級を消費した実績があるため、開発Codexが必要とする長文脈で無理にロードしない。LM Studioの公式案内はCodexで約25kを超える文脈を推奨しているが、4070 12 GBで32kが成立する保証はない。

```powershell
# <MODEL_KEY> と <MODEL_ID> は実際の表示から置換して使う。
lms load --estimate-only <MODEL_KEY> --context-length 32768
# 見積りと空き容量を確認した後のみ実行。
lms load <MODEL_KEY> --context-length 32768
codex --oss --local-provider lmstudio -m <MODEL_ID> -c model_context_window=32768
```

`<...>` はコマンド例の置換記号であり、そのままPowerShellへ貼らない。CodexとLM Studioの版、サポートするAPI（CodexはResponses API）、実際のコンテキスト長、モデルIDを照合する。長文脈が入らない場合は小さいモデルを一つ試すか短いタスクへ絞る。必要な場合だけ承認を得てモデルを追加取得する。自動的な有料API切替を行わない。

接続試験は使い捨てのGit検査フォルダで、既存の小さなテストの失敗を修正する程度とする。読み書き・コマンド実行・試験結果の解釈、ローカルサーバーのログを確認する。接続成功だけで大規模なGodot実装能力を保証しない。

ゲーム用接続は、まずfake backend、次に実際のLLMで同じAPI試験。ゲーム側の設定例にはモデルID、ローカルURL、タイムアウト、出力上限を置く。ホストの任意コマンド、任意ファイル、ネットワークにアクセスさせず、ゲームの観測/操作契約だけを利用する。開発用長文脈とゲーム用短文脈は別に設定し、RTX 4070で両方のモデルを同時ロードしない。

## 8. H6 — テスト・配布・引継ぎ

`tools/test.ps1` でPython単体試験、Godotのheadless試験、アセットのインポート検査を順に行う。存在するテストを実際に実行する。GPUや人間による評価が必要な試験は別にする。

Windows向けexportは、対応テンプレートとpresetがある場合に実施する。例:

```powershell
New-Item -ItemType Directory -Force dist | Out-Null
$Out = Join-Path (Resolve-Path dist) 'CockpitMk1.exe'
& $Godot --headless --path $Project --export-release "Windows Desktop" $Out
```

preset名は既存 `export_presets.cfg` に合わせる。必要な同梱物を確認し、実行版ZIPを作成する。署名や有料配布の手順は初期対象外。GPUなし環境でexportできても、自宅PCで起動・操作を確認するまで実行検証済みと書かない。配布する場合はオープンソースのライセンス・アセット権利も確認する。

自宅での受入試験の順序:

- ゲーム単体を起動し、LLMなしで始動・離陸・操縦・着陸・停止できる。
- Blenderのスクリプトで作った素材がゲームに反映される。
- Python APIで観測・許可された操作を実行でき、結果が実際の機体に反映される。
- fake backend→実LLMの順でチャット連携を検査する。
- 同一場面でゲームのみ、LLMのみ、同時実行を比較する。VRAMピーク、フレーム時間、入力遅延、生成時間、OOMを測る。

ユーザーが遊んで確認する項目は「本人確認待ち」とする。初期段階では追加ハードや課金を解決策として自動選択しない。

## 9. トークン使用量の管理

- `AGENTS.md` は短い共通規則にし、詳細設計は `docs/` から対象の節だけ読む。
- 一つの作業を一つの機能・テストに限定する。画像/大きなGLB/ログ全体を毎回入力に入れない。
- UIの参照は少数のフレーム、タイムスタンプ、仕様、判断根拠を保存する。毎回動画を解析しない。
- 大きなコード変更はクラウドCodex、局所修正は性能が足りる場合にローカルCodexを利用する。ローカル環境構築のためにゲーム実装を止めない。
- 会社の契約の利用枠や社内ポリシーの回避は行わない。使用量・費用の確認は各アカウント/ワークスペースの正規の機能で行う。

## 10. Codexの最終報告

`runs/setup/SETUP_REPORT.md` に以下を出力する。各項目を `PASS / FAIL / BLOCKED / NOT_RUN / USER_CHECK` で区別する。

| 項目 | 合格に必要な証跡 |
|---|---|
| H0 環境 | 実機の版・パス・空き資源 |
| H1 ツール | 実行コマンドの成功、導入した版 |
| H2 スクリプト | 再実行しても破壊しない、依存が復元できる |
| H3 Godot | import・起動・headlessの実行ログ、GUIは本人確認 |
| H4 Blender | CLIで生成したGLBとGodot側インポート |
| H5 LLM | localhost疎通、実推論、必要ならCodex局所修正の実績 |
| H6 配布 | 実行版・ソース・引継ぎ、未確認項目の明示 |

実際に変更したファイル、インストールした製品、手動で必要な作業、起動コマンド、残る制約を列挙する。既存COMMONSを変更していないことを確認する。ゲーム本体の完成、DCS級忠実度、GPU同時実行の達成は、本書の環境検査とは分ける。

## 11. 参照する公式資料

2026-12-23時点で確認した機能の根拠。導入時は実際の版と `--help` を優先し、コマンドの違いを確認する。

- Codex CLI: https://learn.chatgpt.com/docs/codex/cli
- Codex CLI options: https://learn.chatgpt.com/docs/cli/reference
- Codex local environments: https://learn.chatgpt.com/docs/environments/local-environment
- Codex sandbox: https://learn.chatgpt.com/docs/sandboxing
- Codex execution modes: https://learn.chatgpt.com/docs/environments/modes
- Godot CLI: https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html
- Godot Windows export: https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html
- Blender CLI: https://docs.blender.org/manual/en/latest/advanced/command_line/arguments.html
- LM Studio / Codex: https://lmstudio.ai/docs/integrations/codex
- LM Studio server: https://lmstudio.ai/docs/cli/serve/server-start
- LM Studio model load: https://lmstudio.ai/docs/cli/local-models/load
- ChatGPT/Codex shared limits: https://help.openai.com/ja-jp/articles/20001625-understanding-chatgpt-and-codex-shared-usage-limits
