# #1638 / #2505: Empty-bookmark hint — independent review

On 2026-12-20 at approximately 16:56 JST: isolated Windows, Godot 4.7.2, AMD OpenGL Compatibility 1920×1080, Dummy audio. Baseline 071f35aae74964a0e7e90f9187f455b632fae7ab and only the registered menu hunk from Draft c184234f1afd64733d6d51a3403d4b574b962eab. The dedicated existing author test applies viewport pointer/keyboard events to the integrated editor; it reads the actual popup's item model to verify the displayed heading. It does not assert precise glyph pixels or use physical mouse input.

| Case | Stock | Draft hunk |
|---|---|---|
| Empty left-click menu initially | heading absent | heading present; first add available |
| Populated menu opens the saved folder from another address | correct | correct, no empty heading |
| Existing area right-click removes the bookmark | correct | correct, no empty heading |
| Empty left-click menu after removal | heading absent | heading present |
| Peer pane, scene, editing history, selection and playhead | unchanged | unchanged |
| Diagnostic exit | 1, expected red | 0, green |

No product branch, deployment, existing test, user project, or physical desktop state was changed during this independent run. The final #2504-inclusive base must be rechecked before integration.
