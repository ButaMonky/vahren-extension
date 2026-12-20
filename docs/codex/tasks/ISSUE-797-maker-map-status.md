# #797 専用制作画面で地図の状態帯を表示しない

## 範囲と合格条件

- 地図エディターの「物を作る」「地形を作る」に切り替えたとき、地図を表示していない専用ページに地図編集用の下部状態帯を出さない。「ボーン・動き」は従来どおり非表示。
- 専用ページ側の案内・エラー表示を保持する。「高さ」「地形」「区域・配置」など地図モードに戻すと地図の状態帯を表示する。
- #801の記録中操作帯、ボタン、保存、台本や地図の内容、素材は範囲外。Windowsの設定と現用品は変更しない。
- 正規のモードタブと1366×768／1152×648のWindows隔離描画、既存モードへの復帰を対照とする。

事前記録: #797 comment-7882156360、#228 comment-7882156702。
起点: 2fca0b959f9d1dd7e2a59fef547d51fec2696562。担当: 4番。枝: codex/797-maker-map-status。

```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/tests/editor_issue_797_maker_status.gd
allow: docs/codex/reports/ISSUE-797-maker-map-status.md
```
