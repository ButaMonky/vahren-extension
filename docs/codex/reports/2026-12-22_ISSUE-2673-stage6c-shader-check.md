# #2673 段階6c 報告：シェーダーの読み手と安全検査

- 仕様書：docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md（6c。8章の10点は作者の決定ですべて A）
- 新規：`cutscene_script_shader.gd`（読み手と検査・翻訳）、試験 `tests/cutscene_script_s6_shader_check.gd`
- 描くのは 6d（この段階では画面に出ない）

## できたこと
- 文の中の `shader@名前` の区切りを読み、注釈を空白にした ASCII だけを自前の文法で全部読む。読めた語を空白でつなぎ直して Godot に渡す（文法の外は断る。検査と翻訳の食い違いを作らない）
- 断るもの：自作関数の再帰（相互・前方も）、out・inout・sampler の引数、src0〜3 以外への texture など、繰り返しの条件が `i < 数`・`i <= 数` 以外、繰り返しの中で i を書き換える、`#`・`hint_`・使える一覧の外の関数と型、while・do、discard・case・default、vertex・fragment・light などの関数名
- 計算の重み（手伝い関数を展開し、繰り返しは掛け算）と読みの回数を数える。上限 8192
- 6d の呼び口：lookup／build／pack／report。結果に reads・weight・sources・hash

## 仕様に無いので決めたこと
- 使える名前は宣言した物と PI・TAU・E・target_size だけ。uniform と手伝いは使う所より前、入口より後ろには何も書けない
- 重みには繰り返しの比較・`++`・初期の代入も数える。範囲外の texelFetch は端に寄せ（clip は透明）、lod は 0
- 文の入れ子は 40 段、else if の並びは 64 本まで（レビュー指摘：長い並びで Godot の翻訳が数秒止まる）。`2f` のような書き方は断る

## 6d へ持ち越し
- 1 コマの合計、出力 4096、翻訳数、切る設定、固まった記録
- 翻訳の失敗は Godot の文法の失敗だけ分かる（GPU ドライバー側の失敗は分からない見込み）。uniform の数の上限は 6d で確かめる

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s6_shader_check（新規）272/0（使える関数と型の全部を Godot の Shader に通す、sampler 5 種は実際に描いて画素も確認）
- s6_audio 94/0、s6_require 88/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0、s2〜s5：失敗 0
- 独立レビュー：承認。指摘（else if の並びに上限が無い）は直して試験を追加
