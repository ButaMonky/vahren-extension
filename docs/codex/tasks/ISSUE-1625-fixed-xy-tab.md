# ISSUE-1625 設定の固定 X / Y を Tab で続けて入力

通常テキスト1帯の統合オブジェクト設定で、固定 X / Y の編集を行き来できるようにする。X の直接入力中に Tab、Y の直接入力中に Shift+Tab を1回だけ押すと、従来の方法で編集元を確定し、隣の数値の直接入力を開始する。同値または無効な式は従来どおり確定値と履歴を変えない。有効な変更だけを1回記録し、次欄を直さず Esc で閉じられる。履歴は従来の Undo / Redo を使う。

編集画面・単独選択・両欄とも表示され編集可能・両軸ともキーフレームなしに限定。一方にキーがある、複数選択、グループ、施錠、別窓、別帯、時刻や作品が移った場合と、別の操作がすでに焦点を取った場合は、既存の動作を維持する。反対方向の端、Esc / Enter、右クリックメニュー、付加効果、色、拡大率、レイヤー、移動区間、保存・ゲーム処理は変更しない。一般の数値部品や通常の再構築も変更しない。

根拠は既存の [AviUtl2 2.1.21a 静的照合](https://github.com/ButaMonky/vahren-extension/issues/1644#issuecomment-7675304882) と現行 EX の合成入力。物理や実機完全一致は主張しない。2論理寸法で順逆・変値と同値・次欄への追加入力・無効値／取消、編集対象、1回の履歴と Undo / Redo、施錠や別フォーカスの非干渉を検査する。

担当 [#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7803936020)。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1625_fixed_xy_tab.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1625-fixed-xy-tab.md
```
