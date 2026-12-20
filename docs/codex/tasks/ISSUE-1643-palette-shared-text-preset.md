# #1643 パレットから共有の本文プリセット色を1件だけ更新

担当と限定範囲：[管理 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7803374223)。

## 条件
- パレットの保存済みマスを右クリックし、「本文のプリセット色を更新…」を選ぶ。共有色名表に同じ有効な名前が存在し、マスのRGBと異なる場合だけ操作できる。本文が直接HEXと解釈する名前、名前なし、同色、共有表にない名前は対象外。
- 確認には対象色名、旧・新RGB、同じ表を読む別作品の既存同名タグにも表示色が反映されることを示す。既定はキャンセル。確定時には最初のパレット・マス・名前・RGB・表がそのままの場合だけ1件を保存する。
- 取消、旧表示のままの別パレットへの切替、マスや共有設定の再読込や変更、保存失敗は成功扱いにしない。保存が成功しない限り共有表の値と改訂番号を変更しない。
- 通常の色登録、貼付、コピー、名前設定や解除は変更せず、同期や一括置換は行わない。作品・本文、Undo履歴、パレットや名前表の形式、表示経路、別の共有表は変更しない。AviUtl2の同じ操作を見たという仕様ではない。

## 許可範囲
- `prototypes/09_strategy/scripts/strategy/cutscene_color_palettes.gd`
- `prototypes/09_strategy/tests/editor_issue_1643_palette_shared_text_preset.gd`
- `docs/codex/reports/2026-12-17_ISSUE-1643-palette-shared-text-preset.md`

二つの論理寸法の実メニュー・確認の取消と確定、選んだ名前だけ、一度の改訂、履歴・保存本文を照合する。名前と表の異なる対照、変更直後の古い確認、書き込めない表を別に検証する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_color_palettes.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_palette_shared_text_preset.gd
deny: prototypes/09_strategy/data/**
```
