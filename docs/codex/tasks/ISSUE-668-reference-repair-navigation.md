# ISSUE-668：作品の検査から参照・素材の使用箇所へ戻る

2026-12-12 に作者が正式仕様を登録する作業と実装を承認した。担当 Codex。起点は `prototypes-02-09` の `d901b90289227df14afaa767f4a248e49a601ce3`。枝は `codex/668-reference-repair-navigation`。人材・技の往復 #711 と戦場設定 #718 は取り込み済み。#1137 の受入、#1160 の完成確認とつなぐ。#1174 の参照先と呼び出し元の往復や、新しい画面の配置は今回の範囲外。

## 成果

- 通常の「作品の検査」に、参照先が見つからない帯を、編集すべきイベント・場面・帯ごとに出す。親から何度呼び出されても、同じ欠落の同じ使用箇所は一行。別の帯やフィールドの欠落を取りこぼさない。循環、参照深さ、帯数の検査を維持する。
- 普段開く作品でも背景・立ち絵・マスク・台詞音声などの演出素材の欠落を、専用修復中と同じ使用箇所の単位で一覧に出す。既存の同一参照の一括差し替えは作者が選んだ場合だけ使う。修復用に開いた元の配布物の保存制限は維持する。
- 既存の「問題の場所へ」で編集場所へ移る。同名のイベント・場面・帯を表示名や配列順で判断せず、イベントID・場面ID・埋め込みの帯IDの列・素材または参照の種類で特定する。共有シーン参照を何段も越える場合、壊れた帯を編集できる実際の参照元を開く。埋め込みでは既存の選択と修復手段を使って正しい子の内容を直せること。
- 一覧生成後に帯を並べ替えても、押した時点の位置に移る。対象が消えたり別の参照に変わったときは、同じ索引にある別の帯を開かず、一覧を更新する。通常の場面、戦場、人材や技への移動を維持する。
- 参照と素材を置き換え、再検査して修正済みになる。未保存編集、他の帯、試験の元ファイルを維持する。修復作品の下見、厳格な再読込、書き出し後の移設先で通常プレイを確認する。

## 実装と試験の順

1. 同じ表示名の帯が2本とも壊れている試験で、現在の重複と欠落を確認する。検査と修復が共有する使用箇所の識別を決め、参照診断と素材診断に入れる。循環と不正データの既存動作を回帰で確認する。
2. 通常検査と専用修復から既存の編集・差し替えへつなぐ。権威を持つ使用箇所のIDは、差し替えの適用時にも解決し直す。
3. 同名の帯、3段の場面参照、一覧作成後の並べ替え・対象削除、埋め込みの子、素材画像と音声を一つの専用作品で確認する。置換、再検査、保存・再読込、移設後の通常プレイを確認する。作成・編集は既存の製品経路の試験を優先する。
4. 既存の素材修復、通常検査、参照の検査を回帰確認。範囲検査と、実装者と別の独立レビューを行う。作者が明示依頼したこの仕様書の追加は、保護文書の変更として記録する。

## 変更範囲

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_composition.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_asset_repair_editor.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/check_issue_668_paths.gd
allow: prototypes/09_strategy/tests/check_issue_668_paths.gd.uid
allow: prototypes/09_strategy/tests/editor_issue_668_navigation.gd
allow: prototypes/09_strategy/tests/editor_issue_668_navigation.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-668.md
deny: prototypes/09_strategy/tests/acceptance/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

[本線での対象](https://github.com/ButaMonky/vahren-extension/issues/668) · [3段参照と並べ替えの再現](https://github.com/ButaMonky/vahren-extension/issues/668#issuecomment-7564255468) · [欠落素材の通常検査](https://github.com/ButaMonky/vahren-extension/issues/1137)
