# 改行と Godot の付属ファイル（.import・.uid）のきまり
Windows の PC と作業用の環境（Linux）で同じリポジトリを使うときに、`git pull` が止まったり、さわっていないファイルに差分が出たりしないためのきまり（#487）。

## 1. 改行
- 文字のファイル（`.gd`・`.tscn`・`.tres`・`.import`・`.uid`・`.json`・`.md` など）は、リポジトリの中も作業コピーも **LF** にそろえる。決まりはリポジトリの直下の `.gitattributes` に書いてある。Godot は Windows でも LF で書くので、Godot が作り直した `.import` に改行だけの差分が出なくなる。
- `.bat` は Windows 用なので今の改行（CRLF）のまま。絵・音・`.dll`・`.so` などは中身をいじらない（`binary`）。
- `.gitattributes` を変えた後、すでに取ってある作業コピーでは一度だけ次を行う（変更の無い状態で）：
  ```
  git add --renormalize .
  git status        # 何も変わらなければそのままでよい
  ```

## 2. .uid と .import はリポジトリに入れる
- Godot 4.4 から、スクリプト（`.gd`）やシェーダーごとに `.uid`（ファイルの背番号）が作られる。絵や音には `.import`（取り込みの設定）が作られる。どちらも **リポジトリに入れる**（Godot の勧めと同じ）。入れないと、PC で開いたときに作られた物と、ほかの環境で作られた物がぶつかる。
- 新しいスクリプト・シェーダー・絵・音を足すときは、Godot のエディターで一度プロジェクトを開いて（または `godot --headless --path <プロジェクト> --import`）、できた `.uid`・`.import` も一緒にコミットする。
- 足し忘れは次の確認で見つける（PR を出す前に）：
  ```
  python tools/check_godot_meta.py --since origin/prototypes-02-09
  ```
  その時点より後に足した・変えたファイルについて、`.uid`・`.import` の入れ忘れ、元のファイルが無い残り物、リポジトリの中の CRLF を調べる。問題があれば一覧を出して終了コード 1。
- リポジトリ全体の様子を見るとき：`python tools/check_godot_meta.py`（一覧だけ。終了コード 0）。`--strict` を付けると問題があれば 1。

## 3. PC で取り込む（pull）前に
Godot のエディターを開いていると、PC だけに `.uid`・`.import` ができたり、`.import` が書き換わったりする。取り込みが止まったら：
1. エディターを閉じる。
2. 何が変わっているか見る：
   ```
   git status
   ```
3. 自分で直していない `.import` の変更は捨てる：
   ```
   git restore -- "*.import"
   ```
4. 「untracked working tree files would be overwritten」と出て止まったときは、名前の出た `.uid`・`.import`（PC だけにあって、リポジトリにも同じ名前で入ってきた物）を消してから取り込む。消す前に一覧を確かめる：
   ```
   git clean -n -- "*.uid" "*.import"     # 消える物の一覧（まだ消さない）
   git clean -f -- "*.uid" "*.import"     # 一覧が正しければ消す
   git pull
   ```
   リポジトリの `.uid` が正になる。場面（`.tscn`）はスクリプトをパスでも探すので、背番号が変わってもつながる。
5. もう一度 Godot のエディターで開き、新しくできた `.uid`・`.import` があれば 2 の手順でコミットする。

## 4. 今の状態（2026-12-04、作業用の環境で `tools/check_godot_meta.py` を実行）
- 文字のファイルで CRLF のものは無い（`.bat` の2本だけで、決まりどおり）。`.gitattributes` を入れても、ほかのファイルは変わらない。
- `.uid` が入っていないスクリプトなど：442 件（多くは `prototypes/09_strategy/tests/` の試験。画面なしの試験では Godot が `.uid` を作らないため）。
- `.import` が入っていない絵・音：37 件、元のファイルが無い `.uid`：7 件。
- 一覧は報告書 `docs/codex/reports/2026-12-04_issue-487-line-endings.md` に。まとめて入れる・消すかは作者と相談して決める（PC で作られた背番号を正にしたいので、PC 側で入れるのがよい）。
