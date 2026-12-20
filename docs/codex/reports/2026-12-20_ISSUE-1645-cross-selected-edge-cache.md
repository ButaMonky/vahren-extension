# ISSUE-1645 Prepared plain-text right-edge setting reuse

Base: 21484c162968519167a51028faa83a1bf209719a. Scope approval: #1645 comment-7883806055 and #228 comment-7883806347. The old call order mutates the band before ordinary selection restores the cached form. The mutation invalidates both the track and layout fingerprints, even when the ordinary form was ready moments earlier. The existing selection restore runs before that mutation only for the validated, clean, unlinked right edge of a different ordinary plain-text band. Reuses existing synchronous seconds/frames refresh. No changes to shared cache, prewarm policy, or deployment.

## Windows A/B

Godot 4.7.2 on AMD/OpenGL Compatibility, original editor, synthetic GUI events, stopped preview 2.75 s; no screenshot or video capture during sampling. Existing fixture verifies one history entry, correct selected band, unchanged other band, preserved text and inspector widget identity. First draw is Godot frame_post_draw, not hardware presentation. Five samples per timing row; milliseconds.

| Build / size | CPU median / max | First draw median / max | Rebuilds per warm trim |
|---|---:|---:|---:|
| Base, 1366x768 | 484.101 / 543.837 | 609.724 / 647.155 | 1 |
| Candidate, 1366x768 | 13.613 / 17.970 | 46.305 / 56.354 | 0 |
| Candidate, 1080x720 | 15.532 / 17.938 | 51.397 / 54.408 | 0 |

Base 5/10 (the five prepared trim cases distinguish the defect), both candidate sizes 10/10. Each candidate warm case preserves the text widget and correct start/end fields, changes the end via Enter, exercises Undo/Redo, and then changes the start with Enter. Cold, stale text and stale layout still rebuild once and show the correct current values. Stale inputs are model fixtures rather than a new user flow and are applied immediately before release so an existing idle preparation cannot mask them. Already selected and click-without-change stay on the existing path; the latter adds no history. Cold setup and unrelated initial idle spikes remain outside this change.

Existing linked-edge regression: 10/10, including multi-band, keyed, left-edge, neighboring key and invalid overlap. Existing selection regression: 40/40. Both used the candidate on the real Windows GUI and exited 0. Synchronized normally with 6d805d3a2a084c49abb480ac95e12676ad7d7c34; the four approved paths were unchanged by synchronization.

Independent review added assertions for actual other-band preselection, exact other-band equality immediately after release, and shot/selection/time/history equality before Enter. The original 6d805d3a observes target -> other -> target, each at 2.75 s, on Undo field / Undo trim / Redo trim; the candidate preserves that sequence. All non-performance behavior also passes on the original 1366-wide base (only the five warm-reuse expectations are red).
