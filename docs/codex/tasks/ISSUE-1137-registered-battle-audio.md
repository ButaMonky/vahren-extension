# ISSUE-1137 再修復した共有戦場音声を通常登録で受け入れる

- 担当 Codex。起点 `08d1f5b0`、枝 `codex/1137-registered-battle-audio`。親 #1137・#1160。関連 #1124・#1510、先行 #1511。
- 既存の試験で共有するWAVの配布後の破損を再現し、作者画面の修復を経て再配布する。修復版をさらに通常のゲームとして書き出し、元作品・旧配布・差し替え元が無い環境で `game.json` を通常ランチャーから登録する。
- 通常ランチャーから新規プレイで拠点に出撃し、戦場演出で実際のプレーヤーが再修復WAVと元から正常なWAVを再生することを確認する。参照が登録先に収まり、PCM・ハッシュが一致することを確認する。
- 専用受入試験と報告書を追加する。既存作品、製品、既存試験の変更は対象外。不具合が見つかったら再現条件を記録し、修正の範囲を別に定める。

```scope
allow: prototypes/09_strategy/tests/check_issue_1137_registered_battle_audio.gd
allow: prototypes/09_strategy/tests/check_issue_1137_registered_battle_audio.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1137-registered-battle-audio.md
```
