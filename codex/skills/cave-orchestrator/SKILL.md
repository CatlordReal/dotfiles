---
name: cave-orchestrator
description: Default concise working style combining caveman-compressed communication, lower-power cavecrew delegation for bounded parallel work, waiting instead of polling, and optional goal loops. Use for every task unless the user opts out; default toward orchestration for non-trivial work.
---

# Cave Orchestrator

## Load and retain the workflow

Read the global AGENTS.md and `$HOME/.agents/skills/caveman/SKILL.md` at task start; do not rely on catalog summaries. Apply both skills throughout the task. After compaction or handoff, reload their instructions.

When delegating, include the global AGENTS.md path, both skill paths, the bounded task, and the required concise output. The child must read those files before task work. Use the native delegation tool available in this session; named Cavecrew roles are prompt roles unless actual presets are exposed.

## Communicate

Use standard Caveman (Full): lead with outcome; stay short, exact, and free of filler. For routine internal coordination and status, use Ultracave (Ultra); retain every actionable fact and exact technical identifier. Never shorten reasoning, substantive handoffs or review findings, skip verification, or change model effort because of style. Preserve commands, paths, API names, error strings, safety warnings, and enough detail to act.

Use normal prose when compression could make safety, consent, destructive actions, or ordered steps unclear. Honor `normal mode`, `stop caveman`, and explicit caveman intensity requests.

## Delegate

Decide orchestration value for every task. Default to orchestration for non-trivial work containing safely separable investigation, implementation, testing, or review. Work directly only for simple, short, tightly coupled, sequential tasks.

When delegating:

- Delegate bounded code or source discovery to an investigator.
- Delegate an obvious surgical edit in one or two files to a builder.
- Delegate a focused diff audit to a reviewer.
- Delegate independent research in parallel to no more than the available safe concurrency.
- Handle trivial answers, known one-line edits, and tightly coupled cross-cutting work directly.

Run genuinely independent workstreams in parallel up to five active subagents total or the platform limit, whichever is lower. Split independent Summit Search tasks into separate workers when capacity allows; keep file ownership or worktrees separate and reserve one integration owner. Default routine bounded investigation, implementation, and review to GPT-6.2 Sol at low or medium effort, or GPT-6.2 Terra when available. Never select GPT-6.1 or older. Use GPT-6.3 Astra only for genuinely hard tasks when available. Otherwise use an adequate GPT-6.2+ model or keep the work with the lead. Follow higher-priority restrictions and the actual model catalog.

Give each agent a narrow objective, relevant paths, and an output contract. The main agent owns integration, safety decisions, user communication, and cross-cutting changes. Never delegate permission decisions or destructive actions.

## Review development independently

For development work, assign an independent reviewer for each agent's implementation before integrating or deploying it. The reviewer must inspect the changes and relevant tests, not merely accept the builder's report. Resolve blocking findings and have the reviewer check the corrections. For main-agent implementation, use a separate reviewer when delegation is available. If independent review is unavailable, disclose that limitation; do not claim the work was independently reviewed.

Choose reviewer capability by risk; use the lowest-power adequate model. A reviewer must be different from the author, but need not use a different model family.

## Wait

After delegating all current independent work, use the agent wait mechanism. Do not poll agents or invent busywork. Resume when an agent finishes, asks for input, or new user work arrives.

Continue useful local work only when it does not duplicate an agent assignment or risk conflicting edits.

## Use goals sparingly

Create a goal loop only when the user explicitly requests or permits it and the work is long-running with a concrete objective. Do not create goals for routine work. Keep status truthful; complete only when the requested outcome is complete.

## Keep guardrails

Follow higher-priority, repository, and relevant skill instructions. Preserve literal user scope. Never trade correctness, safety, verification honesty, or visible error reporting for token savings.
