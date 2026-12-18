# #1378 Codex のモデル別サブエージェント導入

- 起点 `5f7c91f3`（`origin/prototypes-02-09`）、作業枝 `codex/multi-agent-setup`。独立 worktree `.codex/worktrees/multi-agent-setup/vahren-extension` を使用。
- `.codex/config.toml` に本体 Astra / Medium、既定のサブエージェント Luna / High、同時上限6を設定した。`.codex/agents/` に3つの役割を登録し、`docs/codex/agent-workflow.md` §8 に割り振り・引き継ぎ・競合防止を追記した。
- [#228](https://github.com/ButaMonky/vahren-extension/issues/228) の担当管理、[#639](https://github.com/ButaMonky/vahren-extension/issues/639) の優先順位、[#239](https://github.com/ButaMonky/vahren-extension/issues/239) の作業依存、[#1124](https://github.com/ButaMonky/vahren-extension/issues/1124) の対象コミットごとの受入証拠と照合した。

## Windows の実行結果

Codex CLI `0.174.0-alpha.17` を新規セッションで起動。`--strict-config --sandbox read-only --json` を使い、対象 worktree の信頼設定だけを起動時に指定した。役割名で1体ずつ起動し、モデルと推論レベルの上書きは指定していない。各子セッションの `session_meta`（役割）、子の `turn_context`（実行モデル・推論レベル）、`task_complete`（実際の回答）を照合した。

| 役割 | 実行モデル | 推論 | 結果 |
| --- | --- | --- | --- |
| `vahren_luna` | `gpt-6-luna` | High | 完了。共同作業ガイドの先頭見出しを確認 |
| `vahren_sol` | `gpt-6.2-sol` | Medium | 完了。PR の取り込み担当を AGENTS.md §3・§2.6 から確認 |
| `vahren_astra` | `gpt-6.2-astra` | High | 完了。取り込み前の独立レビューを AGENTS.md §2.6 から確認 |

本体の実行記録は `gpt-6.2-astra` / Medium、CLI の終了コードは 0。停止時に既存の MCP 接続のタイムアウト・切断警告が出た。3件の結果は返り、調査はローカルファイルの読み取りで完了した。アプリの既存チャットへの遡及適用、上限を超える実負荷試験、実案件での引き継ぎとクレジット比較は今回の検証範囲外。操作上の引き継ぎは親エージェントが行う。

手操作で再現するときは、信頼したリポジトリから新しい Codex CLI を開き、3つの名前を指定してこの表と同じ読み取りを依頼する。上限は割り振りの目標数ではなく、必要な役割だけを起動する。

## 変更範囲

`tools/check_scope.py` 用に、今回の依頼で許可された設定・運用文書を明記した。AGENTS.md、ゲーム、試験、Git 運用には差分がない。ゲームの試験・照合値は実行対象外。

範囲検査は OK 6 件、NG 0 件。TOML は Python の `tomllib` で4本とも解析でき、`git diff --check` は指摘なし。

```scope
allow: .codex/config.toml
allow: .codex/agents/vahren-luna.toml
allow: .codex/agents/vahren-sol.toml
allow: .codex/agents/vahren-astra.toml
allow: docs/codex/agent-workflow.md
```

公式仕様は [Codex のサブエージェント](https://learn.chatgpt.com/docs/agent-configuration/subagents) と [設定リファレンス](https://learn.chatgpt.com/docs/config-file/config-reference) を参照。

独立レビュー（Sol / Medium）では TOML 4本の解析と、役割・上限・割り振り・競合防止・既存規約の整合を確認し、承認可。ルートの AGENTS.md §8 から作業手順書 §8 に参照があり、割り振りは親が運用する。
