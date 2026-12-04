# #284 背景ごとにカメラ移動への追従量を設定する

## 1. まとめ

演出エディターで背景の帯を選ぶと、右上に「カメラ移動への追従（％）」が出る。空を 0％、遠くの山を 50％、手前の門を 100％にすると、同じカメラ移動でも奥行きが出る。字幕は画面上の位置を保つ。戦略イベントと戦闘中の演出は同じ描画を使う。

- 起点 `bdf543420f3796d472026a2009cdd471312e8db0`
- 作業枝 `codex/cutscene-background-parallax`
- 作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-parallax-dec04`
- 追従量は 0〜200％。旧作品で指定が省略されていれば 100％。拡大・揺れは全背景に共通で、カメラ経路編集の全体表示は元の配置を示す。追従量は背景の帯ごとの設定。
- 凝った背景を使うときは、カメラを最後まで動かして画面端の余白を確認する。背景の範囲外を自動で埋める指定は今回の設定に含まれない。

![背景の帯と右の追従量](images/2026-12-04_issue-284_background-parallax.png)

## 2. 確認

| 確認 | 成功 | 失敗 |
|---|---:|---:|
| 専用、ヘッドレス | 17 | 0 |
| 専用、Windows OpenGL 1920×1080 | 39 | 0 |
| 専用、Windows OpenGL 1366×768 | 39 | 0 |
| 既存の時間評価・カメラ経路・揺れ・操作帯・編集履歴 | 135 | 0 |
| 既存の戦闘演出 | 24 | 0 |

専用試験は設定値・履歴・JSONの再読込と、戦略イベント画面と戦闘ギミックの描画経路で各層の移動前後と字幕の画素を確認した。入力と画面分析は試験スクリプトで行った。既存の戦闘演出試験では取込操作中に Godot の排他的な子窓が重なる警告が1件出る。3つの製品ファイルを起点の内容へ戻した比較でも同じ警告と成功24・失敗0を再現した。今回の専用試験で ERROR や leaked は出ていない。

C++ と地図の読み書きは範囲外のため、照合値7本の個別実行は省略した。

## 3. 手で確かめる

1. 背景を3本、カメラと字幕を1本ずつ作る。背景を選び、右上で空0、山50、門100を入れる。
2. カメラの横位置に離れた2つのキーを作る。タイムラインを前後に動かし、各層のずれと字幕の位置を見る。
3. 保存して開き直し、山の値が50であることを確かめる。

## 4. 範囲検査


~~~text
OK  docs/codex/reports/2026-12-04_issue-284_background-parallax.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-284_background-parallax.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_background_parallax.gd（許可：prototypes/09_strategy/tests/editor_cutscene_background_parallax.gd）
結果：OK 6 件、NG 0 件
~~~
