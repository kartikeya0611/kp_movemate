# Agent skills

`renewing-the-iphone-app` was written for this project (26 Dec 2026): it renews the 7-day signing and reinstalls the app.
`adding-an-exercise` was written for this project (30 Dec 2026): the muscle an exercise lights, its tips and its video.
The rest are vendored.

## Vendored skills

Copied after review on 2026-12-22: `SKILL.md` + reference guides + `LICENSE` only (no scripts, icons or other-tool configs).
To update one: re-clone its repo, review the diff, copy again, and update the commit below.

| Skill | Source | Commit | License |
|---|---|---|---|
| swiftui-pro | https://github.com/twostraws/SwiftUI-Agent-Skill | f2920b6 (2026-10-26) | MIT |
| swiftdata-pro | https://github.com/twostraws/SwiftData-Agent-Skill | 8051f17 (2026-10-19) | MIT |
| swift-testing-pro | https://github.com/twostraws/Swift-Testing-Agent-Skill | 2d6bba1 (2026-05-17) | MIT |
| swift-concurrency-pro | https://github.com/twostraws/Swift-Concurrency-Agent-Skill | bee3f69 (2026-05-17) | MIT |
| axiom-watchos | https://github.com/CharlesWiltgen/Axiom (`.claude-plugin/plugins/axiom/skills/axiom-watchos`) | 03db103 (2026-12-17) | MIT |

Notes:
- `axiom-watchos` refers to other Axiom skills (axiom-health, axiom-swiftui, …) and Axiom tools that are **not** installed; treat those pointers as unavailable. Consider `axiom-health` at slice 6 (HealthKit).
- `swiftui-pro` assumes iOS 27 by default; the project's deployment target wins.
