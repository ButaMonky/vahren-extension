# Issue #862 取り込んだ物の配置をその場で調整する

旧案は [PR #1065](https://github.com/ButaMonky/vahren-extension/pull/1065)（`348dbf17`）。起点を `origin/prototypes-02-09` の `5f7c91f3` とし、独立した `codex/import-object-followup` で再開した。作業コピーは `C:/Users/Saito/.codex/worktrees/import-object-followup/vahren-extension`。中断した競合中の作業コピーは触らず、見積もり、元の試験と下見を再利用した。

## 実装

- 本線の画像と台帳の保存処理が成功したときだけ調整窓を開く。元の「今すぐ置く」、世界名・分類の案内、素材の検索語を保持する。
- 足元の点と占有マスを画像の上に表示し、足元、占有範囲、物の上面の高さ、通行を調整できる。複数の画像では、素材を切り替えても編集中の数値を保持する。
- 調整は台帳への1回の書き込みで保存する。調整の保存に失敗したら窓と入力を保持し、「見積もりのまま閉じる」では最初に保存した画像と初期値を保持する。既存の素材と戦闘処理には差分がない。
- 回帰試験の途中で、切り替え後の数値欄に前の素材の入力文字列が残り、即時保存で値が混ざることを確認した。素材を切り替えた時点で編集欄の表示も更新するよう修正した。

## 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 見積もり（元PRの試験） | 6 | 0 |
| 取り込んだ物の調整（Windows、画面あり） | 9 | 0 |
| 素材の取り込みの案内・今すぐ置く | 5 | 0 |
| 素材の検索と設定履歴 | 26 | 0 |

調整試験はエディターの実シーンで、検索中の取り込み、最初の保存失敗、複数素材の数値入力と切り替え、調整保存失敗からの再試行、台帳の再読込、見積もりの保持を確認した。意図的に画像を書けない経路を通す1項目では、Godot が PNG 書き込みエラーを出す。後続処理が開かないことまで確認した。実際のマウスによる操作と見た目の受入は未確認。

## 範囲

範囲検査は OK 6 件、NG 0 件。検証用に生成された素材・インポート情報はコミットに含めていない。

```scope
allow: prototypes/09_strategy/scripts/editor/tool_assets.gd
allow: prototypes/09_strategy/scripts/editor/object_import_adjust.gd
allow: prototypes/09_strategy/scripts/editor/object_import_preview.gd
allow: prototypes/09_strategy/tests/editor_import_object_size.gd
allow: prototypes/09_strategy/tests/editor_object_import_adjust.gd
```
