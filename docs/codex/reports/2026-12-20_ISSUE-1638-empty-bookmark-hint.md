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

## 17:33 JST recheck after #2504

Official base 3108e4893ad921c31260a2a9d3f4622b4fba39d5; locally merged source tree 4e2270f364a61915cdd84d6ca05f7521f5fd0a13. Dedicated bookmark acceptance and the untouched #2504 address acceptance both exited 0 on the same isolated Windows/Godot/AMD entry point. The disabled empty heading appeared before the first add and after remove; add, reopen and context-menu removal remained available, and the peer pane, playhead and author history remained intact. The #2504 case submitted four visible address entries, observed both address error reasons and the existing back-navigation reason, and retained normal navigation/back recovery and peer author state. The exact address test blob came from the approved base; no source or fixture code changed after this check.

The approved management specification is the separate one-file commit ea093b73. The standard global-deny classifier still reports that management task-document path when comparing the whole series; product, test and required report are in scope. This is not a policy or checker modification.
