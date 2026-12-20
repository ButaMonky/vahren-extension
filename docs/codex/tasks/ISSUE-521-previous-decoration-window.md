# ISSUE-521 直前の大戦場に戻る際の飾り再生成

起点 `60605a9eb911cef9f9644be9a82b785f3296ce89`。管理範囲は #521 comment-7881542769 および #228 comment-7881542906。先行 #2619 / #2620 の統合は管理担当が判断する。

通常の大戦場だけ、直前一窓の既存の飾り行を明示的に再利用する。既定は無効で、作者下見・マップ編集・共通既定、画像・深度テクスチャ、戦闘、保存、現用設定は変更しない。乾燥時・同じ戦場、窓、カメラ、見通し、静物に限る。地形・高さ・地図・静物・視点・倍率・天候・見通しの違い、カメラなしでは従来通り再生成する。

512×512通常戦闘・Windows AMDの同じ往復で旧方式と全RGBA、色、深度、配置、戦闘に差がないこと、地形変更で旧保持を破棄すること、拒否対照、通常と作者入口の違いを確認する。表示到達の実測を3回ずつ、保持一窓のメモリを画像と分けて記録する。外部素材や画像は同梱しない。

```scope
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/slope_renderer.gd
allow: prototypes/09_strategy/tests/check_issue_521_previous_decoration_window.gd
allow: docs/codex/reports/2026-12-20_ISSUE-521-previous-decoration-window.md
```

