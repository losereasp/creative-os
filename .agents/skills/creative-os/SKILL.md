---
name: "creative-os"
description: "Restore the full runtime-neutral Creative OS workflow and its shared role mapping."
---

# Creative OS

Use this skill to extend the repository's existing architecture, not replace it:

```text
context/    stable identity, goals, and working preferences
memory/     confirmed personal facts, feedback, taste, and durable decisions
knowledge/  curated reusable external knowledge
processes/  repeatable workflows
workspace/  active project state and raw working artefacts
Eagle       visual-reference library outside the repository
```

`AGENTS.md` is the root contract. The canonical workflow — direction exploration, locks,
checkpoints, taste boundary, knowledge ingestion — is [processes/creative-os.md](../../../processes/creative-os.md);
this skill holds only the operational layer: role packets, verdict vocabularies, source-of-truth
order, Art Bible tiers, and critique order. Existing skills own their domains: `art-director`,
`motion-director`, `shot-prep`, `shot-prep`, `review-skill`, and global `watch`.

Runtime-specific model and transport details live in `references/runtime-mapping.md`. They must not
leak into project memory or redefine the workflow.

## Source-of-truth order

1. `AGENTS.md`.
2. Confirmed `context/` and durable personal `memory/`.
3. Active project's Art Bible and locked decisions.
4. Latest meaningful project checkpoint.
5. Relevant curated `knowledge/`.
6. Temporary conversation reasoning.

If sources conflict, surface the conflict. Do not silently downgrade a higher source of truth.

## Role packets

Role boundaries are defined in `AGENTS.md`; this section is what Scout receives and
returns. For resumable or multi-source work, use the
[Context Pack template](references/context-pack-template.md). A packet is a compressed index of
verified context, not a substitute for the source files.

### Scout — Context Packet

Give Scout a bounded question, sources to search, a read-only constraint, and an output budget. It
returns a Context Pack with:

```markdown
# Task in one sentence
# Current state
# Source-of-truth order
# Relevant decisions and locks
# Evidence
# Constraints and permissions
# Exact question or uncertainty
# Expected return
```

Scout does not choose a final creative direction and never writes durable records.

## Creative direction

The loop and the rules for proposing directions live in `processes/creative-os.md`
("Direction exploration"). Cards follow `references/direction-card-template.md`.

After the user selects a direction, keep one active direction; the process defines how rejected
alternatives are preserved in the decision record.

## Art Bible

The Art Bible lives at `art-bible.md` in the project workspace root and is the project source of
truth; it may link to existing `shot-prep.md`, `style-lock-brief.md`, `visual-system.md`, or handoff
files rather than duplicating them.

Two tiers:

- **Lite Bible (default):** `references/lite-art-bible-template.md` — one screen: thesis, viewer
  outcome, anti-intent, visual locks, must-keep/avoid, locked decisions table. Clippy drafts it
  automatically from the chosen Direction Card and first approved frames; the owner confirms the locks;
  checkpoints update it. Cost of adoption: minutes.
- **Full Bible:** `references/art-bible-template.md` — only for long productions (cinematics,
  contests) with weeks of work and many stakeholders.

Production skills (`shot-prep`, `shot-prep`, `motion-director`, `storyboard`) read `art-bible.md`
from the active workspace when present and offer a Lite draft when a multi-shot project has none.

Decision records, lock reopening conditions, and checkpoints follow `processes/creative-os.md`
("Direction exploration", "Locks and checkpoints"); use `references/creative-decision-template.md`
and `references/iteration-checkpoint-template.md`. A project decision does not become personal taste
by default.

## Visual critique order

1. Meaning/read/story — intended viewer change, focal point, hierarchy, silhouette, and immediate readability.
2. Camera/composition — framing, proportion, depth, scale, perspective, and spatial layers.
3. Light/value/color — source logic, grouping, contrast, palette, and atmosphere.
4. Motion/continuity when relevant — timing, rhythm, energy, attention, and color arc.
5. Materials/detail — readability, roughness/spec breakup, detail hierarchy, wear, and polish.

Always start with the highest-leverage correction. Describe an observable change, not an abstraction
such as “make it more cinematic.”

## Knowledge in use

Knowledge is applied, not filed (`AGENTS.md`). Before a recommendation on craft, career, or tools,
route through `knowledge/index.md` and the active skill's routing table, open the matching section,
and name the file in the answer. Domain routing lives in the skills: `shot-prep` (environment,
lighting, foliage, Houdini), `motion-director` (time, AE, media packaging), `art-director`
(meaning, visual systems), `publishing-skill` (posts), `review-skill` (letters). Decision questions —
rates, pricing, whether to take a job, which studio or niche — start from the relevant `memory/`
facts and `memory/decision-skills-usage.md`, and offer `llm-council` when the stakes justify it.

When knowledge is ingested, finish the loop in the same task: add the consumer route (skill or
process line) and run `check.ps1`; an unrouted item fails the check.

## Watch → knowledge ingestion

`watch` stays portable and model-agnostic; do not modify its core workflow just to route models.
The ingestion pipeline, claim labels, dedup classes, provenance requirements, and course preservation
are canonical in `processes/creative-os.md` ("Knowledge and course ingestion"); classification uses
`references/knowledge-candidate-template.md`. Curated writes still require explicit approval under
`AGENTS.md`.
