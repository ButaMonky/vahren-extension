# 通常戦闘の全面演出の背後にある描画を省く

## 1. まとめ

#785。通常戦闘で不透明な全面演出を表示する間、戦場とHUDの描画を省く。戦闘の刻みと戦場の更新は続け、透過する演出または演出終了では戦場が見える。1920×1080の同一試験内で、最大描画呼び出しは164回から32回に減った。最初の遅いフレームは残っている。

起点 `5cc4263f9928daca66b712539406b502a703bd29`。作業場所 `%LOCALAPPDATA%/Temp/vahren-lua-author-reference-671`。

| 切り分け | 結果 |
| --- | --- |
| 再生位置を変えるCPU処理 | 修正前のp95は1.64 ms。初回区間の描画完了待ちはp95 23.32 ms |
| 戦場とHUD | 修正前の表示切り替えで、戦場とHUDがある場合164回、戦場を隠してHUDがある場合162回、両方を隠すと32回。HUDの寄与が大きい |
| 切り替える条件 | 画面全体を塗る演出だけ。地図に固定した粒子を持つ演出、透過合成、地図編集の下見では背面が必要 |
| 見た目 | 同じ演出の上下で戦場・HUDの表示を切り替え、画面全体のRGBAバイト列が一致した。演出後は戦場とHUDを同じ更新で表示する |
| 残り | 修正後も最初の区間に遅いフレームが出る。描画完了待ちに含まれるGPU・ドライバ・表示の待ちの内訳は未確認 |

## 2. 計測

Godot 4.7.2、OpenGL Compatibility、AMD Radeon Graphics、1920×1080、垂直同期なし。各区間は8回のウォームアップ後に60フレーム。専用計測で背面の表示を反転して同じ実行内で比較した。通常戦闘の進行ありでは、通常の更新を1/120秒ずつ進めながら描画完了までを測った。

| 計測の条件 | p50 | p95 | 最大 | 最大描画呼び出し |
| --- | ---: | ---: | ---: | ---: |
| 戦場・HUDを描く（強制表示、中盤） | 8.84 ms | 10.37 ms | 29.16 ms | 164 |
| 隠す（中盤） | 8.04 ms | 9.19 ms | 11.66 ms | 32 |
| 戦場・HUDを描く（強制表示、終盤） | 8.93 ms | 10.13 ms | 10.85 ms | 164 |
| 隠す（最初の計測区間） | 7.64 ms | 19.39 ms | 20.21 ms | 32 |
| 隠す（戦闘進行あり、終盤） | 8.10 ms | 9.28 ms | 9.58 ms | — |

`bench_battle_layered_seek.gd` を、ウィンドウ付きOpenGLで実行すると再現できる。先行計測でも最初に遅い区間があり、背面の描画を省くだけでは原因の全体を説明できない。

## 3. 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 合成比較・画面全体の画素一致 `editor_layered_cutscene_parity.gd` | 67 | 0 |
| 通常戦闘の進行を含む計測 `bench_battle_layered_seek.gd` | 67 | 0 |
| 戦闘演出の重なり `editor_gimmick_cutscene_layers.gd` | 50 | 0 |
| 粒子の地図・画面座標 `editor_cutscene_particle_spaces.gd` | 34 | 0 |

初回の通常戦闘の区間も含めた合成比較は、修正前 p95 24.96 ms、修正後の最終走 p95 20.75 ms。修正後の先行走は p95 24.49 ms。初回の最悪値が安定して下がったとは判断していない。修正前は、全面演出中の背面の非表示を求める回帰試験2件が失敗した。

地図の読み書きとC++に変更なし。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-785-battle-cutscene-render.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/gimmick_view.gd（許可：prototypes/09_strategy/scripts/gimmick_view.gd）
OK  prototypes/09_strategy/scripts/main.gd（許可：prototypes/09_strategy/scripts/main.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/tests/bench_battle_layered_seek.gd（許可：prototypes/09_strategy/tests/bench_battle_layered_seek.gd）
OK  prototypes/09_strategy/tests/editor_layered_cutscene_parity.gd（許可：prototypes/09_strategy/tests/editor_layered_cutscene_parity.gd）
結果：OK 6 件、NG 0 件
~~~
