# 通常戦闘の発光を段階ごとに計測

## 1. まとめ

#785。発光の明部抽出・横と縦のぼかし・最終合成を止めても、発光の元画面を毎回描き直す段階で遅いフレームが出た。元画面の更新も止める対照では、描画待ちが下がり16.67 ms超は2走とも0回。発光を載せる前の絵を全画面のビューポートに作る処理が、この作例で次に細分化する箇所。製品の描画コードには変更なし。

起点 `959910e6a075d1eed946088a1ccba0e2751bafc8`。作業場所 `%LOCALAPPDATA%/Temp/vahren-lua-author-reference-671`。

## 2. 比較

Godot 4.7.2、OpenGL Compatibility、AMD Radeon Graphics、1920×1080、垂直同期なし。書き出して移した同じ作品を通常戦闘で開き、各行でエンジンを起動し直した。発光範囲は250×320で、ゆがみを外した。立ち絵と残像、部分合成と白黒を残した。画像読出しと事前待ちは無し。最初の60フレームと次の60フレームで同じ12時刻を繰り返した。

| 段階 | 描画待ち p95 前半／後半 | 16.67 ms超 前半／後半 | 最大描画呼び出し |
| --- | ---: | ---: | ---: |
| 0 元画面、空の発光処理面 | 17.49／7.79 ms | 4／3 | 27 |
| 1 明部抽出まで | 19.04／8.09 ms | 4／3 | 28 |
| 2 横ぼかしまで | 19.15／7.71 ms | 7／3 | 29 |
| 3 縦ぼかしまで | 20.27／8.18 ms | 6／2 | 30 |
| 4 最終合成まで | 20.07／21.18 ms | 7／4 | 31 |
| -1 元画面の更新を止める | 8.61／4.47 ms | 0／0 | 7 |
| 0 再走 | 21.75／7.40 ms | 8／1 | 27 |
| -1 再走 | 9.22／4.87 ms | 0／0 | 7 |

段階0の再走では、再生位置変更のp95は1.95 ms、描画開始から完了信号までは19.69 ms。段階-1ではそれぞれ1.42 msと8.38 ms。描画開始から完了まではCPU、GPU、ドライバを含む観測時間で、GPU実行時間単独ではない。段階ごとの小さい差は実行ごとの揺れの範囲。以前の全画面4本の計測では明部抽出の負担が大きく、今回の小さい1本の結果はその条件に一般化しない。

## 3. 再現と残り

- `VAHREN_PROBE_EFFECTS=glow`、`VAHREN_PROBE_IDLE=0`、`VAHREN_PROBE_READS=0`、`VAHREN_PROBE_GLOW_STAGE` に `-1` または `0`〜`4` を設定する。
- Godotを `--path prototypes/09_strategy --windowed --resolution 1920x1080 --rendering-driver opengl3 --script res://tests/bench_cutscene_startup_probe.gd` で起動する。段階の指定を外すと既存と同じ描画。
- 8走すべて33成功・0失敗。段階-1は画面更新そのものを止める診断であり、製品の高速化としては使わない。元画面内の親の描画と子の合成のうち、どちらが余分に再描画されるかが残る。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-785-battle-glow-stages.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/bench_cutscene_startup_probe.gd（許可：prototypes/09_strategy/tests/bench_cutscene_startup_probe.gd）
結果：OK 2 件、NG 0 件
~~~
