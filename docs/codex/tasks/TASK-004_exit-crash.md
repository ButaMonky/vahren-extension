# TASK-004：終了するときに DLL が落ちる問題（0xC0000005）を直す（C++）

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（**PR #5 を取り込んだ後**。`git log --oneline -5` に `828b1e9` があることを確かめる。無ければ始めずにユーザーに伝える）
- 作業ブランチ：`codex/TASK-004-exit-crash`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-004.md`
- **C++ を変えてよいタスク**です。`AGENTS.md` の 7 章「C++ を変えるとき」を必ず読んでから始めてください。
- TASK-003 と同時に進めてよい（さわるファイルが重ならない）。TASK-003 が先に取り込まれていたら、5 章の最後の手順も行う。

---

## 0. 問題
Windows で、画面ありの試験（例：`tests/editor_check.gd`）を終えてプロセスが終わるとき、**4回に1回くらい**、
アクセス違反（終了コード `0xC0000005` ＝ `-1073741819`）で落ちる。保存や戦闘の結果は正しく出ている。
Windows の障害記録では、落ちた場所は `libbattle.windows.x86_64.dll` のオフセット `0x11d253`（今の DLL の場合）。
TASK-001 の報告書（`docs/codex/reports/2026-11-23_TASK-001.md` の 1262〜1275 行あたり）にも記録がある。
エディターを使う人が「終了時にエラーが出た」と感じるので直したい。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/native/godot/**
allow: prototypes/09_strategy/native/core/battle_core.*
allow: prototypes/09_strategy/native/core/terrain_mesh.*
allow: prototypes/09_strategy/native/core/audio_engine.*
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/scripts/audio/audio.gd
allow: prototypes/09_strategy/tests/exit_stress.ps1
deny: prototypes/09_strategy/native/third_party/**
deny: prototypes/09_strategy/bin/libbattle.linux.x86_64.so
```

- 報告書（`docs/codex/reports/`）はいつでも書いてよい。報告書に貼る画像やログは `docs/codex/reports/images/TASK-004/` に置く。
- `native/SConstruct`・`native/third_party/`（借りたライブラリ）は**変えない**。
- Linux 用の `.so` は変えない（Claude が組み立て直す）。
- 直すのに上の外のファイルが必要だと分かったら、**変えずに**報告書の「聞きたいこと」に書いて止める。

## 2. 進め方（この順に。飛ばさない）

### 手順 A：まず落ちることを数で確かめる（直す前）
1. `prototypes/09_strategy/tests/exit_stress.ps1` を作る。中身：
   - 引数：`-Godot <console.exe の場所>`、`-Runs <回数>`（既定 20）、`-Out <結果ファイル>`（既定 `exit_stress_result.txt`、リポジトリの外の一時フォルダを推奨）
   - 次の5つの試験を、それぞれ `-Runs` 回、**画面あり**（`--headless` を付けない）で順に動かす：
     `res://tests/editor_check.gd`、`res://tests/editor_objects.gd`、`res://tests/editor_gimmick.gd`、`res://tests/editor_marks.gd`、`res://tests/editor_codex_01.gd`
   - 1回ごとに終了コードを記録し、最後に試験ごとの「回数・正常（0）・0xC0000005・それ以外」を表で出す。
   - ファイルの頭に、日本語で使い方を書く。
2. 直す前の DLL のまま、`-Runs 20` で回し、表を報告書に貼る（落ちる回数が0なら、`-Runs 40` でもう一度。それでも0なら、そう書いて手順 B に進む）。

### 手順 B：落ちた場所を関数の名前まで突き止める
1. 調べるための DLL を作る（**この DLL はコミットしない**）：
   `scons platform=windows target=template_release use_mingw=yes debug_symbols=yes`（`prototypes/09_strategy/native` で）
   - `SConstruct` は変えずに、コマンドの引数だけで記号（関数の名前の情報）を入れる。
2. その DLL で手順 A を回し、落ちたときの障害記録から「障害の発生したモジュールのオフセット」を読む：
   `Get-WinEvent -FilterHashtable @{LogName='Application'; Id=1000} -MaxEvents 5 | Format-List TimeCreated, Message`
3. オフセットを関数の名前と行に直す：
   - `objdump -p ..\bin\libbattle.windows.x86_64.dll | Select-String ImageBase` で ImageBase を読む
   - 住所 ＝ ImageBase ＋ オフセット（16進数で足す）
   - `addr2line -f -C -e ..\bin\libbattle.windows.x86_64.dll 0x<住所>`
4. 出た関数の名前・ファイル・行と、障害記録の該当部分を報告書に貼る。2回以上落ちたら、全部について調べる。

### 手順 C：原因に合った最小の直しをする
Claude が考えている原因の候補（**手順 B の結果で確かめてから**直すこと。当たっていなければ別の原因を探す）：

1. **いちばん怪しい**：`native/godot/sprite_batch.cpp` の 306 行あたり `static thread_local std::vector<float> px_, py_;`。
   MinGW で作った DLL の `thread_local`（スレッドごとの変数）は、スレッドが終わるときに後片付けが走る。
   DLL がもう外された後にそれが走ると落ちることがある。手順 B で落ちた場所が `__emutls`・`__cxa_thread_atexit`・`std::vector` の後片付け・`tls` に関係していれば、これが原因。
   **直し方**：`thread_local` をやめ、`px_`・`py_` を `SpriteBatcher` の**メンバー変数**（`std::vector<float>`）にする。中身の計算は1文字も変えない。
2. 音の部品（`AudioNative` / `vx::AudioEngine`）：miniaudio の音のスレッドが、終了時にまだ動いている。手順 B で `ma_` で始まる関数や `audio_engine.cpp` が出たらこれ。
   **直し方**：`AudioNative` が消えるとき（デストラクタ、または `_notification` の `NOTIFICATION_PREDELETE`）に `eng.shutdown()` を確実に呼ぶ。`scripts/audio/audio.gd` の `_exit_tree()` から止める関数を呼ぶのでもよい。
3. ほかの `thread_local`・`static` な Godot の型（`Ref<>`・`String`・`PackedArray` など）を、DLL が外された後に片付けている。`grep -rn "thread_local\|static .*Ref<\|static .*String" native/godot native/core` で探す。

- 直しは**原因の場所だけ**にする。整理・名前の変更・ついでの改善はしない。
- 直しが50行を超えそう、または 1 章の外のファイルが要る場合は、直さずに報告書に「原因・直し方の案」を書いて止める。

### 手順 D：正式な DLL を作り直して確かめる
1. 記号なしで作り直す（**これをコミットする**）：
   `scons platform=windows target=template_release use_mingw=yes`
2. 直した DLL で手順 A を `-Runs 20` 回し、**5つの試験すべてで 0xC0000005 が0回**になること。表を報告書に貼る。
3. 「同じ種なら同じ結果」が変わっていないこと（`--headless` で実行）：
   - `res://tests/check_determinism.gd` → `CHECKSUM ... hash=cb28a9fe94cc8b20` と `同じ種で同じ結果：はい`
   - `res://tests/check_switch.gd` → `hash=cff916ab0a8e1e91` と `同じ種で同じ結果：はい`
   - `res://tests/check_structures.gd`・`res://tests/check_strategy.gd` → エラーなく最後まで動く
   この直しは計算の結果を変えないはずなので、**照合値が1文字でも変わったら失敗**。原因を調べて報告書に書く。
4. `res://tests/check_audio.gd`（`--headless`）がエラーなく動く。

## 3. やってはいけないこと
- `SConstruct`・`native/third_party/` を変える。組み立ての引数で最適化の設定（`-ffast-math` など）を足す。
- 記号入り（`debug_symbols=yes`）の DLL をコミットする。
- 戦闘の計算（`battle_core.*`）の中身を変える（原因が `battle_core` だった場合も、計算の結果が変わる直しはしない）。
- 落ちる試験のほうを変えて落ちないようにする（例：試験の最後で強制終了する）。
- 原因が分からないまま、それらしい所を手当たり次第に変える。

## 4. 報告書に必ず書くこと（`AGENTS.md` 5 章に加えて）
- 手順 A の表（直す前）と、手順 D の表（直した後）
- 手順 B の障害記録・ImageBase・計算した住所・`addr2line` の出力
- 原因の説明（なぜ落ちていたか）を、初心者にも分かる言葉で3〜5行
- 直した差分の説明
- 2 章 D-3 の照合値の出力をそのまま
- 組み立てたときのコマンドと、出力の最後の20行
- 使った MinGW・SCons・godot-cpp の版

## 5. 確認の手順のまとめ
1. 2 章 D の 1〜4 が全部できた
2. TASK-003 の `tools/check_scope.py` がすでに取り込まれていれば：
   `python tools/check_scope.py --spec docs/codex/tasks/TASK-004_exit-crash.md --base origin/prototypes-02-09` → NG 0 件
   （まだ無ければ、`git diff --stat origin/prototypes-02-09...HEAD` を貼り、1 章の外が無いことを自分で確かめる）
3. `git status` がきれい
4. `AGENTS.md` 3 章の「終わり方」どおりに push して、プルリクエストを出す（取り込みはしない）
