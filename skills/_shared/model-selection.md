---
name: model-selection
description: Model and effort selection for android-developer agents — cost tiers, per-agent assignments, and opus+xhigh override paths. Reference when delegating to or overriding an android-developer specialist.
effort: low
---

# Model & Effort Selection (android-developer)

Companion to the orchestrator's model-selection reference. This file pins the
**android-developer** per-agent assignments and the override paths the agents
expose. Frontmatter in `agents/*.md` is the source of truth — keep this table in
sync with it.

## Cost Tiers

| Model | Relative Cost | Use For |
|-------|---------------|---------|
| **haiku** | 1x (baseline) | Mechanical remediation, dependency operations, formatting |
| **sonnet** | ~20x haiku | Implementation, review, test generation, routing |
| **opus** | ~40x haiku | Architecture selection, deep threat analysis |

A haiku prompt over 100K tokens costs 5x its base rate, so a haiku agent with a
large context loses most of its price advantage.

## Effort Levels

`low` ○, `medium` ◐, `high` ●, `xhigh` ⬣, `max` ⬛.

- The aliases resolve to Opus 5.6, Sonnet 5.6 and Haiku 5.5. All three accept `low`
  through `max`, so every `effort:` in the table is live, the haiku ones included.
  An organization or provider can hold an alias back; read the live value from `/model`.
- Reserve `xhigh` for the hardest long-chain reasoning (architecture trade-offs,
  module-graph design, deep threat modeling).

## Per-Agent Assignment

| Agent | Model | Effort | maxTurns | Override path |
|-------|-------|--------|----------|---------------|
| `android-developer` (router) | sonnet | medium | 40 | — routes work to specialists |
| `android-phone-developer` | sonnet | high | 50 | → `opus` + `xhigh` for novel, cross-module design |
| `kotlin-architector` | opus | xhigh | 50 | already top tier; self-limits scope at Low complexity per § Complexity Triage |
| `and-test-generator` | sonnet | high | 50 | — sonnet sufficient for pattern work |
| `and-security-auditor` | sonnet | high | 50 | → `opus` + `xhigh` for deep threat modeling (review-only: `disallowed-tools: Write, Edit`) |
| `and-code-fixer` | haiku | medium | 30 | — deterministic minimal-diff remediation |
| `and-dependency-manager` | haiku | low | 30 | — mechanical version-catalog/CVE operations |

## Applying an Override

**Standalone only.** Under an orchestrating plugin pass no `model`: each agent runs
on its frontmatter tier, and the orchestrator can deny a call that asks for a higher
one.

Pass `model`/`effort` on the `Task()` call (per-invocation; does not edit
frontmatter). Only override when complexity warrants it — the sonnet/high default
covers the overwhelming majority of Android work. `and-security-auditor` keeps its
`disallowed-tools: Write, Edit` restriction regardless of model: fixes route to
`android-developer:and-code-fixer`.
