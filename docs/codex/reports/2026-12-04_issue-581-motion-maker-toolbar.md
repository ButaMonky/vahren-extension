# #581 ボーンの制作画面で再生・キー・履歴を探す

| 作者の操作 | 変更 |
| --- | --- |
| 保存してから向きや表情を変える | 作品を開く・保存・履歴の行と、組み立て・動き、向き・表情・口の形を選ぶ行を分けた。 |
| 止めて一コマ進め、今の位置にキーを置く | タイムラインの一段目に再生とキーを集めた。既存の一コマ送りと、右欄にあったキー追加を使う。 |
| 区間を決めて前後の姿勢を確認する | 二段目に再生範囲・時間軸・前後コマをまとめた。前後コマを有効にしたときだけ詳細が出る。 |
| 押せないボタンの理由を知る | 履歴の有無、キーの選択、始点と終点の条件をツールチップで確認できる。 |

Mohoが再生位置を動かす操作と時間軸上のキーを近くに配置している点を参考にしました。ボタンと数値入力は本作の既存の部品を使っています。 [Mohoの時間軸の説明](https://www.lostmarble.com/moho/manual/timelinewnd.html)

![1366×768で前後コマの詳細を開く](images/2026-12-04_motion-maker-toolbar-1366.png)

## 画面で確認した経路

1. 地図エディターの「ボーン・動き」で見本を開き、編集を「動き」に変える。
2. 一コマ先へ送り、再生と一時停止を確かめる。
3. 「キーを追加」を押し、ボタンとCtrl+Z／Ctrl+Yの両方で取り消しとやり直しを行う。
4. 前後コマの設定を展開し、下の時間軸と操作が見えることを確かめる。

開始コミット `5c136bd`、作業枝 `codex/motion-maker-toolbar`。三つの既存試験は、操作が2行に分かれたため、制作の帯の直下だけから探す処理を帯全体から探す処理に変えました。既存の期待値と制作データの形式はそのままです。
![1920×1080で同じ再生・キー・表示の並び](images/2026-12-04_motion-maker-toolbar-1920.png)

狭い画面では Godot が論理の横1920を1366ピクセルに縮めて表示するため、画面内に収まるかは論理範囲を、実際の画面サイズは保存した画像の寸法を確認しました。文字が小さく見えるため、ボタン名は「移動」「複製」などに短くし、操作対象を各列の見出しと説明に残しました。

## 試験

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| ボーンの操作の帯（Windows、1366×768） | 18 | 0 |
| ボーンの操作の帯（Windows、1920×1080） | 18 | 0 |
| ボーンの操作の帯（画面なし） | 17 | 0 |
| 制作画面のまとまり | 17 | 0 |
| 長い動きの時間軸 | 38 | 0 |
| ボーンの複数キー編集 | 18 | 0 |
| 表情差分 | 10 | 0 |
| 編集中の動きで試験戦闘 | 1 | 0 |
| 口の形の制作 | 11 | 0 |
| 動きの値グラフ（起点と変更後で同じ） | 23 | 1 |

変更前の専用試験は成功0、失敗1でした。変更後は実際のウィンドウの座標にマウス入力を渡し、再生・キー・履歴を確認しました。表情差分の試験は元の本線でPNGを選ぶボタンが見つからないため成功1、失敗1でした。設定欄のグループ内から同じボタンを探すように変えると、成功10、失敗0になりました。別の既存試験で値グラフの保存・再読込に失敗し、元の本線でも同じ箇所に再現しました。このPRで扱うグラフの変更は入口の文字だけです。

## 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-581-motion-maker-toolbar.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_motion-maker-toolbar-1366.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_motion-maker-toolbar-1920.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/editor/motion_rig_timeline.gd（許可：prototypes/09_strategy/scripts/editor/motion_rig_timeline.gd）
OK  prototypes/09_strategy/tests/check_motion_trial.gd（許可：prototypes/09_strategy/tests/check_motion_trial.gd）
OK  prototypes/09_strategy/tests/check_portrait_expression.gd（許可：prototypes/09_strategy/tests/check_portrait_expression.gd）
OK  prototypes/09_strategy/tests/editor_motion_toolbar.gd（許可：prototypes/09_strategy/tests/editor_motion_toolbar.gd）
OK  prototypes/09_strategy/tests/editor_mouth_studio.gd（許可：prototypes/09_strategy/tests/editor_mouth_studio.gd）
結果：OK 9 件、NG 0 件
~~~
