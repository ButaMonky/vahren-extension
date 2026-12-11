# ISSUE-801 破壊条件を使う登録作品の通常タイトル再開

- 担当 Codex、起点 `258db57a506227cc90ed07a999a9e04b6f1e7d06`、枝 `codex/801-object-destruction-resume-acceptance`。関連 #1160、先行 #1417。
- 作者画面で条件を挿入して作った地図を作品に組み込み、ゲームとして書き出す。元の作品と地図を参照できない場所に移設し、ゲーム選択画面から通常ゲームに登録する。
- 通常タイトル、拠点・部隊の選択と出撃を通す。独立した範囲被害の台本で別の物と対象を順に壊す。指定した物が壊れた直後、合図前の刻みで F5 を使う。ゲームのプロセス終了後に同じプロフィールで通常タイトル「続きから」を開き、待ち時間、一度の合図、戦果、章の結末を保存なしの場合と照合する。
- 試験を専用プロフィールに隔離する。製品コードと既存試験は変更範囲外。試験、独立レビュー、範囲検査、PRの照合を記録する。

```scope
allow: prototypes/09_strategy/tests/check_issue_801_object_destruction_resume.gd
allow: prototypes/09_strategy/tests/check_issue_801_object_destruction_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-801-object-destruction-resume.md
```
