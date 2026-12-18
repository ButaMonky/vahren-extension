# Draft #2428 の作者本文欄を一度だけ検証する

[#228 担当範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7840067188)。起点 `c8e975d8f200adcf203b868cee697126b951c0f7`。専用枝を本線へ統合しない。試験対象は旧 `f6ecaf895a01b0593b5d8e0f91984131863ca1ad` と新 `4423d8629534e137a3346c87875af0b6fba13849` で同一の専用試験。既存Godot 4.7.2セットアップをLinuxで再利用する。

```scope
allow: .github/workflows/verify-2428-author-wait-fit-once.yml
allow: docs/codex/reports/2026-12-18_ISSUE-1563-author-wait-fit-dedicated-proof.md
```

この仕様の直後にワークフローを初回追加したpushだけを使う。既存のCIと製品を変更しない。旧版が保護38件を満たし案内7件だけ不成立の場合のみ、新版45件・既存文字待ち27件を順に扱う。実子の自然終了、標準出力と標準エラーの別々の終端、診断、残留を確認し、不成立なら後続停止。再試行・別バージョン・免除を使わない。資格情報、私有素材、生ログを公開せず、件数、終了状態、照合値だけ残す。実画面と性能は範囲外。
