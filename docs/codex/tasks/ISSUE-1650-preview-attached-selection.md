# ISSUE-1650 編集プレビュー：付加効果の選別部品（第1段・未接続）

- 担当：Dot 3
- 承認：[担当管理 #228 の第1段](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7823425532)
- 起点：`6d685fae78d387462a5ef7d1ea0866c99f90ebc9` (`prototypes-02-09`)
- 枝：`dot/1650-preview-attached-selection`
- この仕様一枚を先に記録する。以下の範囲で、新規の純粋な選別部品と専用試験を用意する。今回、作品からこの部品を呼ぶ接続は行わない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_attached_selection.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_attached_selection.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1650-preview-attached-selection.md
deny: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_preview_fade.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_preview_object_blink.gd
```

## 契約

- `static func find_index(items: Variant, policy: int, first_name: StringName, alternate_name: StringName = &"") -> int`。成功は入力配列の元の番号（0始まり）。候補がなければ `-1`。値・設定の複製または参照、選別後の配列、状態を返さない。
- `PHYSICAL_SINGLE = 0` は、入力配列の項目が物理的に1件だけで、その項目がONかつ指定名に一致した場合だけ選ぶ。OFFを先に取り除いて複数を単独へ変えない。
- `ONE_ENABLED = 1` は、入力配列全体から明示的な真偽値 `false` だけを数から除く。映像・音声・別の名前を絞る前に、ONの総数が1件と分かった場合だけ名前を見る。真を2件以上、同名の真を2件以上、他の名前だけが真、または全OFFは不成立。名前の照合は文字列または StringName の完全一致。空の第2名は別名指定なし。空の第1名・未定義policyは不成立。
- 非配列、候補記録の型が辞書ではない場合、または元が真偽値ではない `enabled` を読み飛ばして、別の項目を有効化してはならない。名前の照合を行うON項目で `filter_name` が文字列系でない場合も不成立。数値範囲・種類・対象の全検証は呼出側に残し、既存の `Attached.valid` の代わりに使う部品ではない。
- 元配列の順序・記録の同一性・OFF値を不変にする。選別は配列を組み直さず1回以内、物理1件モードの個数確認は定数時間。描画、入力・履歴、プレビューの色・α・効果の順、既存の除外条件、別帯・素材や作品・音・ゲームには関与しない。

## 合格条件

1. 試作09 Godot 4.7.2 の専用 `editor_issue_1650_preview_attached_selection.gd`。実 `Filters.kind_for` と `Filters.initialize` が作る記録を使い、`Attached.valid` で有効な対照を保証する。0件・物理1件・OFF前後・同名2ON・他種/実音量フェードON、無効bool（数値、文字列、欠落）、元index・値と辞書同一性を確認。別帯・元姿勢のダミーデータは選別が外側へ書き込まない対照で、実描画の証明ではない。
2. 独立した小型検証プロジェクトだけでは、現行定義から写したテスト用固定値を使用し、明示 `--standalone` を付ける。専用部品自身を実行する論理試験だが、既存の効果定義・保存・本物の画面を読み直した結果とは区別する。修正後に公式試作09上の専用試験も別に確認する。
3. 仕様先行後、共通部品が無い元の試験は指定した不足理由と実終了1、その後、同一試験・新部品で成功数と0失敗・実終了0。構文/未知エラーやUI/GPU/本体での使用を合格の代わりにしない。実行環境が成立していなければ、先行仕様と試験素材だけを準備し、RED/GREENを未確認と報告する。
4. 変更は、この仕様の先行1枚と scope の新規3パスだけ。既存の3効果のhelper、各Canvas、登録/保存、既存保護試験、Fadeの別候補は不変。実作品への接続、連鎖実行器、PNGの色調追加、発光による既存除外の解除は別承認。
