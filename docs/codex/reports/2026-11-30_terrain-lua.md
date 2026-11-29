# 地形の戦闘開始スクリプト（Lua）

| 項目 | 結果 |
| --- | --- |
| 「地形を作る」で入力・保存・再読込 | 草地、土、雪、砂の本文を世界の地形定義に保存。エディターを閉じて新しく開き、本文と改行を確認。 |
| 試験戦闘で地形ごとに1回 | 32×24の地図で草地288マス・土456マス・岩場24マス、草地のうち2マスに雪の覆い。試験戦闘ボタンから別プロセスで起動し、草地・土・雪が各1行、空欄の岩場と未使用の砂は0行。 |
| ゲーム側の入口 | 通常戦闘・試験戦闘・戦略の自動戦闘で、開始時だけ地面と覆いを確認。穴と見た目だけの崖面は対象外。地形ID順に処理。 |
| 後から追加する場所 | terrain_lua.gd の api にゲーム用の関数を登録する。今回は log と、参照用の terrain_id のみ。 |
| エラー | 保存前に構文検査。2行目の誤りに地形名・ID・行番号を表示し、前の保存内容を維持。実行時の失敗はその地形について記録して次へ進む。 |
| 動作環境 | Windows x86_64・Godot 4.7.2で実機確認。既存のLinux x86_64構成にも同じ版のLuaAPIを同梱し、Linuxの実行は未確認。 |

![「地形を作る」のスクリプト欄](images/terrain-lua-maker.png)

## 動かし方と決定

1. 「地形を作る」の戦闘開始時の欄に `log("開始 " .. terrain_id)` を入力し、「この世界に保存」を押す。
2. 同じ世界の地図で、その地形を複数のマスに塗る。試験戦闘を開く。
3. 試験戦闘のログを開き、該当する地形IDの行が1つあることを確かめる。

- 本文自体が開始時の処理。煩雑な関数定義は不要。各地形の実行環境は独立し、作者のコードにファイルやOSの操作は公開しない。
- 地形が存在しない地図では作者のLuaを呼ばない。マス数によらず同じ種類を一度だけ呼ぶ。
- 使用部品は Godot LuaAPI v2.1-beta11 の標準Lua 5.4版。配布元・ライセンスとWindows/Linux用のライブラリを addons/luaAPI に同梱。Windowsの作者側でコンパイラーやLuaの別途導入は不要。
- TASK-107は保留。天気・積雪・雪解けの処理は今回の範囲外。

## 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| editor_terrain_lua | 11 | 0 |
| editor_terrain_maker | 25 | 0 |

初回はWindowsの子プロセス出力の文字コードで日本語が崩れ、自動照合が失敗した。ゲーム自身のUTF-8ログを読む形に変え、表示中の試験戦闘ボタンをクリックして再確認した。

| 戦闘照合 | 結果 | 照合値 |
| --- | --- | --- |
| check_determinism | 合格・失敗0 | cb28a9fe94cc8b20 |
| check_switch | 合格・失敗0 | cff916ab0a8e1e91 |
| check_strategy | 合格・失敗0 | dcedb91280542acf |
| check_climb | 15・失敗0 | 13ab8986ad71cb77 |
| check_effects | 22・失敗0 | 82ce807572a4cf71 |
| check_terrain_effects | 16・失敗0 | e98d8714e5bed192 |
| check_move_types | 20・失敗0 | e451754a4e21329a |

作業の起点は prototypes-02-09 の d20b508。作業ブランチは codex/terrain-lua-hook。

初回の範囲検査は OK 17 件、NG 0 件。

## マージ前の確認

### 同梱した Lua

標準の Lua 5.4.5（PUC-Rio）を、Godot LuaAPI v2.1-beta11 の通常版 `gdextension.zip` から組み込んだ。Windows x86_64 の DLL と Linux x86_64 の SO の両方で、埋め込みの版表示が `Lua 5.4.5` だった。両ファイルと同梱の LICENSE は配布アーカイブ内のものとバイト単位で一致した。アーカイブの SHA-256 は `d27808165e0573c85450862948cf502a4ae6b21ba1b33271ab67ad49c04ef157`。Lua と LuaAPI はともに MIT ライセンスで、配布元の著作権表示・許諾文を同梱した。[LuaAPI の配布版](https://github.com/WeaselGames/godot_luaAPI/releases/tag/v2.1-beta11)・[Lua のライセンス](https://www.lua.org/license.html)

### PR に含まれるファイル

| 区分 | リポジトリのルートからのパス |
| --- | --- |
| 追加 | `docs/codex/reports/2026-11-30_terrain-lua.md` |
| 追加 | `docs/codex/reports/images/terrain-lua-maker.png` |
| 更新 | `docs/editor-guide.md` |
| 追加 | `prototypes/09_strategy/addons/luaAPI/LICENSE` |
| 追加 | `prototypes/09_strategy/addons/luaAPI/README.md` |
| 追加 | `prototypes/09_strategy/addons/luaAPI/bin/.gdignore` |
| 追加 | `prototypes/09_strategy/addons/luaAPI/bin/libluaapi.linux.template_release.x86_64.so` |
| 追加 | `prototypes/09_strategy/addons/luaAPI/bin/libluaapi.windows.template_release.x86_64.dll` |
| 追加 | `prototypes/09_strategy/addons/luaAPI/luaAPI.gdextension` |
| 更新 | `prototypes/09_strategy/scripts/editor/editor_main.gd` |
| 更新 | `prototypes/09_strategy/scripts/editor/terrain_maker.gd` |
| 更新 | `prototypes/09_strategy/scripts/editor/terrain_maker_form.gd` |
| 更新 | `prototypes/09_strategy/scripts/main.gd` |
| 更新 | `prototypes/09_strategy/scripts/strategy/strategy_battle.gd` |
| 追加 | `prototypes/09_strategy/scripts/terrain_lua.gd` |
| 追加 | `prototypes/09_strategy/tests/check_terrain_lua_limits.gd` |
| 追加 | `prototypes/09_strategy/tests/editor_terrain_lua.gd` |
| 更新 | `tools/run_tests.ps1` |

### 作者のスクリプトの実行範囲

各地形の開始時に新しい Lua 環境を用意する。作者に渡す名前はログを書く `log` と地形 ID の `terrain_id` の2つ。ゲーム側は本文の読み込みと命令数の監視のために `load` と `debug.sethook` を使う。作者の本文は専用の環境でテキストとして読み込む。

| 確認対象 | 試験で呼び出したもの |
| --- | --- |
| ファイル・OS・外部モジュール | `io.open`、`os.getenv`、`require`、`dofile`、`loadfile`、`package.searchpath` |
| 文字列の実行・内部の参照 | `load`、`debug.getinfo`、`getmetatable` |
| 乱数・時刻 | `math.random`、`math.randomseed`、`os.time`、`os.clock` はすべて無効 |
| その他の組み込み関数 | `collectgarbage`、`print` |

各呼び出しの前後にログを置き、直前のログだけが残ること、エラーが本文の2行目と利用できない名前を指すことを個別に検査した。許可した計算とログ出力は同じ入口で確認した。

| マージ前に追加した試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| check_terrain_lua_limits（通常の計算とログ1項目、禁止した呼び出し15項目、同じ種での戦闘2項目） | 18 | 0 |

種 `12345` で草地に開始スクリプトを設定し、戦闘を2回、決着まで実行した。どちらも草地のログは `[地形Lua:grass] grass=6` の1行、戦闘結果は `tick=3246 winner=1 hash=51d5af49ae1cb90c` だった。この試験は途中で部隊に命令を出さずに進める。上表の従来の戦闘照合7本は初回に確認済み。今回の追加差分は試験と報告書の2ファイル。最終の範囲検査は OK 18 件、NG 0 件。
