# 描画性能の測り方

描画性能を比較する場合は、本編と同じ描画コードを使う B パッド進入プレビューを計測する。計器が同じ状態になる固定視点なので、旧美術と更新後、LLM 有無を同じ構図で比較できる。PowerShell 7 をプロジェクトルートで開く。

~~~powershell
.\tools\Measure-Graphics.ps1 -Case game -Art legacy -Seconds 25 -HD
.\tools\Measure-Graphics.ps1 -Case game -Art industrial -Seconds 25 -HD
~~~

LLM と併走する場合は、自宅 PC のローカル推論器で実際の生成を開始し、5 秒の暖機と計測時間を通じて同じ負荷を続ける。-LlmProcessId には生成を担当するプロセスの数値 ID を指定する。プロセスの存在を定期確認するので、待機中のモデルを測った場合は生成時の結果と分けて記録する。

~~~powershell
Get-Process -Name 'llama-server'
.\tools\Measure-Graphics.ps1 -Case llm -Art industrial -Seconds 25 -HD -LlmProcessId 12345
~~~

- -HD を付けると 1920×1080、外すと 1280×720 のウィンドウ。計測時は VSync と FPS 上限を解除する。FPS は Godot が処理したフレーム数をサンプル秒で割った値。フレーム時間は単調時計による連続フレーム間隔。
- runs/graphics-* の summary.json に FPS、p50/p95/p99/最大フレーム時間、GPU 名、ウィンドウサイズ、ピークメモリ、LLM PID の生存確認を保存。frames.json は Godot の出力、memory-samples.json は起動から採取した時系列。
- WDDM が取得できる場合、ゲームと指定した LLM プロセスの専用・共有メモリを個別に記録する。nvidia-smi が利用できる場合は GPU ごとのデバイス全体の VRAM も記録する。NVIDIA のデバイス値には OS や他アプリが含まれる。取得不能時は null または空配列で、共有メモリは専用 VRAM から区別する。[Windows の GPU メモリ指標](https://devblogs.microsoft.com/directx/gpus-in-the-task-manager/) · [NVIDIA SMI のメモリ指標](https://docs.nvidia.com/deploy/nvidia-smi/)
- 比較時は解像度、GPU、ドライバ、同時に動くアプリ、LLM のモデル・コンテキスト長・生成量を揃える。各条件を複数回実行し、p95/p99 と装置全体の VRAM の余裕を確認する。操縦中のフレーム間隔は通常の sorties の frame_ms も参照できる。

開発機は Iris Xe。描画ありの単体計測を実施した。WDDM カウンターと CIM へのアクセスに制限があり、専用・共有 GPU メモリは取得できなかった。ローカル LLM 同時実行と 1080p での操作評価は自宅 PC の確認項目。

## 開発機の単体計測

Intel Iris Xe、Godot 4.8 Compatibility、1280×720、暖機 5 秒、測定 12 秒。各 1 回の固定視点での値。

| 美術 | FPS | p50 ms | p95 ms | p99 ms |
|---|---:|---:|---:|---:|
| 従来 | 248.72 | 3.98 | 4.53 | 5.06 |
| 更新後 | 200.98 | 4.76 | 6.31 | 7.67 |

[従来の計測 JSON](../runs/graphics-20261223-173255-479-game-legacy/summary.json) · [更新後の計測 JSON](../runs/graphics-20261223-173317-259-game-industrial/summary.json)
