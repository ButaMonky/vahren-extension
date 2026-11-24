# AGENTS.md（Codex 向けの説明書）

このファイルは、OpenAI Codex がこのリポジトリで作業するときに最初に読む説明書です。
Claude（Anthropic）も同じリポジトリで作業しています。**あなたの作業は Claude が確認（レビュー）します。**
**受け渡しは GitHub（`ButaMonky/vahren-extension`）で行います。** 仕様書は GitHub から取り込み、作業の結果はブランチを push してプルリクエストで出します（2 章の 6 と 3 章）。
プロジェクト全体の説明・方針は `CLAUDE.md` に書いてあります。**必ず先に `CLAUDE.md` も読んでください。**

---

## 1. このプロジェクト（短く）
- ヴァーレントゥーガのように、ユーザーがシナリオを作れるドット絵の戦略シミュレーションを、Godot 4.7 で1から作っています。
- 今いちばん新しい試作は `prototypes/09_strategy/`。戦闘（C++ の GDExtension）・マップエディター・戦略画面・音の仕組みが入っています。
- 作者（ユーザー）はゲーム制作の初心者です。日本語で、専門用語は短く説明してください。

## 2. 必ず守ること
1. **書く文章はすべて日本語**：コードのコメント、画面の文字、コミットメッセージ、報告書。
2. **頼まれた仕様の範囲だけを作業する**。ついでの書き換え・整理・名前の変更はしない。気づいたことは報告書の「気づいたこと」に書く。
3. **さわってよいファイル**は、作業の仕様書（`docs/codex/tasks/` の中）の ```` ```scope ```` の欄に書いてあります（`allow:` が許すファイル、`deny:` が禁止するファイル。`*` は `/` をまたがない、`**` はまたぐ）。**欄に無い場所は変えないでください。** 報告書（`docs/codex/reports/`）はいつでも書いてよい。
   次は、仕様書に何と書いてあっても**変えない**：
   - `CLAUDE.md`、`AGENTS.md`、`.gitignore`、`docs/codex/tasks/`（仕様書）
   - `prototypes/01_height_map` 〜 `prototypes/08_editor`（過去の試作。記録として残す）
   - `prototypes/*/native/SConstruct`（C++ の組み立ての設定）
   - `prototypes/09_strategy/data/audio/local/`（手元専用。中身は借り物の曲を指している）
   - Claude が書いた合格の試験（仕様書に「変えてはいけない」と書いたもの）
   `prototypes/*/native/`（C++）と `prototypes/*/bin/`（組み立て済みの .dll / .so）は、**仕様書で許したときだけ**変えてよい（7 章）。
4. **地図ファイルの形式（vahren-map 版1）を壊さない**。今ある地図（`data/maps/*.json`）が今まで通り開けて、保存しても中身が変わらないこと。
5. **素材**：リポジトリに入れてよいのは自作か、再配布してよいと確認できたものだけ。外から画像・音を持ってこない。
6. **git**（くわしい手順は 3 章）：
   - 作業は必ず **GitHub の最新** から始める。仕様書で指定された元のブランチ（例：`prototypes-02-09`）を `git pull` してから、指定のブランチを作る。
   - こまめに、意味のまとまりごとにコミットする。メッセージは日本語で「何を・なぜ」。
   - **push してよいのは、自分の作業ブランチ（仕様書で指定された `codex/...`）だけ。** 最後に push して、プルリクエストを出す。
   - **merge（まとめる）・rebase・force push・ほかのブランチへの push はしない。** プルリクエストの取り込みは、Claude が確認してユーザーが行います。
   - 作業ツリーに関係ないファイルの変更を残さない（`git status` がきれいな状態で終わる）。
7. **最後に必ず報告書を書く**（下の 5 章）。報告書が無い作業は確認できないので、受け取れません。

## 3. 作業する環境（Windows）と、始め方・終わり方
- リポジトリの場所：ユーザーのフォルダは `C:\Users\Saito\Documents\迫真戦記\vahren-extension`。**自分用のコピー（clone・worktree）で作業してもかまいません。** ただし、どこで作業しても、必ず GitHub の最新から始めて、GitHub に push して終わること。（フォルダ名に日本語が入っています。PowerShell では `-LiteralPath` を使うと安全です）

### 始め方（毎回この順に）
1. `git status` が空（変更なし）であることを確かめる。ほかの作業の変更が残っていたら、何もせずに止めてユーザーに伝える。
2. `git fetch origin`
3. `git switch <元のブランチ>` → `git pull`（元のブランチは仕様書に書いてある。例：`prototypes-02-09`）
4. `git switch -c <作業ブランチ>`（仕様書に書いてある。例：`codex/TASK-003-terrain-types`）
5. `git rev-parse --show-toplevel` と `git rev-parse HEAD` の結果を、報告書に書くために控えておく。

### 終わり方（毎回この順に）
1. 仕様書の「確認の手順」を全部実行し、結果を報告書に書く。報告書もコミットする。
   `tools/check_scope.py` がある場合は、必ず回して NG 0 件を確かめ、出力を報告書に貼る：
   `python tools/check_scope.py --spec docs/codex/tasks/<仕様書>.md --base origin/<元のブランチ>`
2. `git status` がきれいなことを確かめる。
3. `git push -u origin <作業ブランチ>`
4. プルリクエストを出す。行き先（base）は元のブランチ。題名は `TASK-番号：内容`、本文は報告書の「1. まとめ」と報告書のファイル名。
   `gh` コマンドが使えるなら：`gh pr create --base <元のブランチ> --head <作業ブランチ> --title "..." --body-file <本文のファイル>`
   使えないときは push だけして、ユーザーに「GitHub でプルリクエストを出してください」と伝える。
5. **取り込み（merge）はしない。**

- Godot 4.7.2：
  - 画面つき：`%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe`
  - コンソール（出力が見える）：同じフォルダの `Godot_v4.7.2-stable_win64_console.exe`
  - `godot` というコマンドは無いので、上の場所を直接呼ぶ。
- 試作を開く：`--path prototypes/09_strategy`
- 初めて開くとき・クラスが見つからないと言われたとき：先に `--headless --path prototypes/09_strategy --import` を1回実行する。
- 確認用のスクリプトの実行：
  - 計算だけの試験（画面なし）：`<console.exe> --headless --path prototypes/09_strategy --script res://tests/<名前>.gd`
  - エディターの試験（描画が要る）：`--headless` を付けずに実行する（窓が一瞬開いて閉じる）。例：`<console.exe> --path prototypes/09_strategy --script res://tests/editor_check.gd`
- PowerShell の出力の日本語が文字化けすることがあります。結果はファイルに UTF-8 で書き出すと読みやすいです：
  `& $godot ... 2>&1 | Out-File -Encoding utf8 out.txt`

## 4. GDScript を書くときの注意（このプロジェクトで実際につまずいた所）
- Godot 4.7 は「型が決まらない `:=`」をエラーにします。辞書や配列から取り出した値・`get()` の戻り値・三項演算子の結果などは、`var x: int = ...` のように**型を書く**。
- 変数の名前を、親クラスのメソッドや組み込みの名前と重ねない（例：`_set`・`events`・`name` は避ける）。重ねると警告がエラーになることがあります。
- 1行で書ける短い関数でも、コメントで「何のためか」を日本語で書く。
- ラムダ（`func(): ...`）を関数の引数の途中で何行にもわたって書くと、構文エラーになりやすい。長くなるなら名前のある関数にして `.bind()` を使う。
- `match` の中に複数行のラムダを入れない（構文エラーになった）。
- 新しいファイルの頭には、そのファイルの役目を日本語で数行書く（今あるファイルと同じ書き方）。
- インデントはタブ（今あるファイルに合わせる）。
- 書いたら、そのファイルを `--check-only` で確かめる：`<console.exe> --headless --path prototypes/09_strategy --check-only --script res://scripts/editor/<ファイル>.gd`
  （オートロードの `Bridge` や `Audio` が「見つからない」と出るのは、この確かめ方の都合なので気にしなくてよい）

## 5. 報告書（必須）
- 報告書はプルリクエストに含める（作業ブランチにコミットする）。
- 場所：`docs/codex/reports/` に、`YYYY-MM-DD_<仕様書の番号>.md` という名前で作る（例：`2026-11-24_TASK-001.md`）。
- ひな形：`docs/codex/reports/TEMPLATE.md` を写して埋める。
- 書くこと（要点）：
  - 仕様書の項目ごとに「できた／一部できた／できなかった」と、その理由
  - 変えた・作ったファイルの一覧と、それぞれ何をしたか
  - 増やした関数（ほかの所から呼べるもの）の一覧と使い方
  - 実行した試験と、その結果（出力をそのまま貼る。成功も失敗も）
  - 手で確かめる方法（ユーザーが画面で試す手順）
  - 分かっている問題・やり残し
  - Claude やユーザーに聞きたいこと（仕様が曖昧だった所で、自分がどう判断したか）
  - コミットの一覧（`git log --oneline <元のブランチ>..HEAD` の結果）
  - 作業した場所（`git rev-parse --show-toplevel`）と、始めたときの元のブランチのコミット（`git rev-parse HEAD`）
- 報告書もコミットに含める。

## 6. 困ったとき
- 仕様書と今のコードが合わないとき・仕様が曖昧なときは、**勝手に大きく変えず**、いちばん安全な方を選んで進め、報告書の「聞きたいこと」に書く。
- どうしても進められないときは、そこまでの作業をコミットして、報告書に「どこで止まったか・何が分かれば進めるか」を書き、push してプルリクエストを出して終わる（題名の頭に「【途中】」を付ける）。

## 7. C++ を変えるとき（仕様書で許したときだけ）
- この PC には MinGW-w64・SCons・godot-cpp が入っていて、Windows 用の DLL を組み立てられる。
- 組み立てのコマンドは次の1つだけ（`prototypes/09_strategy/native` で）：
  `scons platform=windows target=template_release use_mingw=yes`
  調べるときだけ `debug_symbols=yes` を足してよい。**その DLL はコミットしない**（最後に上のコマンドで作り直す）。
- **`SConstruct` は変えない。** 引数で最適化の設定（`-ffast-math`・`-O3` など）を足さない。「同じ種なら同じ結果」を守るための設定（浮動小数点の最適化を切る）が入っているため。
- 借りたライブラリ（`native/third_party/`）は変えない。
- C++ の計算の中心（`native/core/`）は Godot に頼らない普通の C++ のまま書く。Godot の型を使うのは `native/godot/`（つなぎ役）だけ。
- 乱数は自前のもの（`battle_core.h` の乱数）だけを使う。`rand()`・`std::random_device`・時刻を使わない。
- 辞書（`std::unordered_map` など）の並び順で結果が変わる作りにしない。ユニットなどは番号の順に処理する。
- 変えたら必ず、仕様書の「同じ種なら同じ結果」の試験を回す。**照合値が変わってよいのは、仕様書に「変わる」と書いたときだけ。**
- Linux 用の `.so` は作らない・変えない（Claude が組み立て直して照合値を比べる）。
- 報告書には、組み立てのコマンド・出力の最後の20行・使った MinGW / SCons / godot-cpp の版・照合値の出力を貼る。
