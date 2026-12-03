# Issue #432　通常戦闘の完了刻みを保存し、別の戦闘へ戻す

起点 352988c5005ed036022f008adb67c018dfdac8cd、枝 codex/battle-checkpoint-state。内部用の保存と復元を用意した。同じ初期設定から別の戦闘を構築し、24刻みで保存した部隊、追尾弾、崩落した橋と足場、変化途中の地面、待機条件と予約を読み戻せる。戦略のF5・ロード・勝敗の受け渡しは従来の経路を使う。

| 確認 | 結果 |
| --- | --- |
| 次の1刻み | 命令、実際の座標と体力、弾の位置、落下後の足場、地面の高さ、発火済み状態と予約が一致 |
| 継続 | 24刻みのファイルから復元し、追尾弾の着弾と当たり判定、Lua開始条件の40刻みでの発火、129刻みの地図切替を経て134刻みまで比較。切替は1回だけ |
| 読み込み失敗 | 途中で切れた記録、未知版、別の戦闘の種、台本にない予約は拒否。外側の照合値が正しく、内側のC++記録だけ壊れた場合も、地図・操作設定・予約を含め実行中の状態は全バイト一致 |
| 同じ種と地図で設定だけ異なる場合 | 攻城AIの設定、陣営の役割、橋の差し替え先、切替先の外部台本を個別に変え、別の戦闘として拒否 |
| 既存セーブ | 通常の戦略開始と勝敗後のセーブ・ロードを既存試験20件で確認。領地・経験値など、戦略で結果を改めて適用する処理は追加していない |

## 保存の境目

- `BattleSim.prepare_checkpoint()` を0刻みに呼んだ戦闘だけ対象とする。通常の戦闘起動には初期ハッシュ計算を足さない。`BattleSim.step()` を完了してから `capture_checkpoint()` を呼ぶ。同じ初期状態を準備した別の戦闘に `restore_checkpoint(bytes)` で戻す。
- C++の版付き記録は体力・効果・部隊と経路、兵種定義、乱数列、追尾・貫通・跳弾・連鎖、待機中の技と残る判定、地面の通りやすさを持つ。空間索引、歩行区域、経路探索の作業用領域を組み直す。過去の命中通知、描画専用の光線や発射通知は再送しない。
- GDScriptは地形・高さ・覆い、物の差し替え、発火済み番号・時刻と予約、地形変化の進み具合を持つ。新しく初期化した地図・兵種・攻城AI・地形と配置物の定義・解決済みの台本を照合する。長さ・版・ハッシュ・番号を調べ、復元に使う値がそろってから入れ替える。未発火のLua条件だけ、元の台本から作り直す。保存上限は128 MiB。C++の地図寸法上限は縦横2,048。
- 将来UIにつなぐときは、別の初期戦闘に復元し、成功後に画面と戦闘を差し替える。
- 今回のGDScript復元は**保存時点が同一地図上、洪水の処理がなく、体力を持つ配置物がない戦闘**が対象。崩落で差し替わる橋など、体力を持たない物は対象に含む。保存済みの予約で別地図へ進むことはできる。地図切替後の再保存、景観の燃焼、建物との連携、洪水、音や画面の途中状態、結果の適用済み記録、戦略への接続は後続。対象外は保存／復元を拒否して案内する。通常の戦闘結果を同じに固定する機能ではない。

## 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 継続する戦闘と異常記録の専用試験（最終） | 26 | 0 |
| 照合値 | 7本一致 | 0 |
| 既存の戦略セーブ・結果再開 | 20 | 0 |
| C++単体の別インスタンス確認（一時スクリプト） | 90刻みで記録全バイト一致 | 0 |

- Godot 4.7.2。公式ランナーで `check_battle_checkpoint`、照合値7本、`check_campaign_result_resume` を一括で実行。開発前の専用試験は保存入口がないため意図どおり失敗1件。確認範囲を広げた専用試験は同じ取込済み隔離コピーと別プロフィールで再実行し、初期設定の4差分を照合に含める前は22成功・4失敗、追加後は26成功・0失敗（起動から終了まで1.99秒）。最後の変更はGDScriptだけで、下記DLLを再利用した。
- 照合値は決定性 `cb28a9fe94cc8b20`、地図切替 `cff916ab0a8e1e91`、戦略 `dcedb91280542acf`、階段 `13ab8986ad71cb77`、効果 `82ce807572a4cf71`、地形の効果 `e98d8714e5bed192`、動き方 `e451754a4e21329a`。
- 同じC++の小規模戦場をMinGWで単体実行。24刻みのC++記録3,496バイト。別の兵種速度と切断記録を拒否し、復元後90刻みの記録が一致した。性能の代表値としては扱わない。
- 画面・GPUの試験は対象外。変更範囲検査 OK 8件、NG 0件。実行ログ `%LOCALAPPDATA%/Temp/vahren-432-verified` と `vahren-432-logs`。

## Windows DLL

MinGW GCC 16.2.0、SCons 4.11.1、godot-cpp 4.5（27d9dd2）。`SConstruct` はそのまま。依存ライブラリは既存の静的キャッシュを使用し、この枝のソースと生成物は隔離した。

~~~powershell
scons platform=windows target=template_release use_mingw=yes
~~~

終了コード0。`bin/libbattle.windows.x86_64.dll` のSHA-256は `8169c78eb8dc3a39409125b483368d0b2ab2d27c6b701ad585a0b349e24e8610`。

~~~text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
scons: <SDK>\bin\libgodot-cpp.windows.template_release.x86_64.a is up to date.
Compiling shared core\battle_checkpoint.cpp ...
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
Linking Shared Library ...\bin\libbattle.windows.x86_64.dll ...
scons: done building targets.
~~~

関連 [#432](https://github.com/ButaMonky/vahren-extension/issues/432)・[戦闘途中の保存条件を調べた#426](https://github.com/ButaMonky/vahren-extension/pull/426)。
