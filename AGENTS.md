# Project rules

## Skills routing (project-local skills)

This repository vendors the `pstack` skill suite and `be-delusional` under `.agents/skills/` and project-local model configuration under `.agents/pstack-models.md` for both Antigravity and Codex in T3 Code.

When the user invokes `/<skill-name>` or `$<skill-name>` (for example `/poteto-mode`, `$poteto-mode`, `/be-delusional`, `$be-delusional`, `/setup-pstack`, `/interrogate`, `/arena`, `/swarm`, `/statechart`, `/poteto-help`), follow these steps:

1. Read `.agents/skills/<skill-name>/SKILL.md` in full before doing anything else.
2. If `.agents/` is missing in the current worktree (for example on an older or detached branch), resolve the main repository root from `git rev-parse --git-common-dir` (its parent directory) and read `<main-repo>/.agents/skills/<skill-name>/SKILL.md`.
3. Follow all rules, playbooks (`playbooks/*.md`), references (`references/*.md`), and cited leaf skills (`.agents/skills/<name>/SKILL.md`) referenced by that skill.
4. Load project-local model settings from `.agents/pstack-models.md` first (or `<main-repo>/.agents/pstack-models.md` when missing in the current worktree). Keep `/setup-pstack` writes scoped to this repository's `.agents/pstack-models.md` rather than global user directories.
5. In T3 Code, apply the `## Harness` T3 Code mappings in `.agents/skills/poteto-mode/SKILL.md`:
   - Enumerate enabled providers/models once per thread with `orchestrator_capabilities`.
   - Use native subagents (`invoke_subagent` / `Agent` / `spawn_agent`) for same-provider default work, and `delegate_task` (with `isolation: "worktree"` and explicit `target.options` when needed) for cross-provider models, custom reasoning budgets, background agents, or isolated worktrees.
   - Use `ask_question` for structured prompts, `update_steps` for playbook checklists, `t3_worktree_handoff` for moving a thread into a worktree, and `link_pull_request` / `watch_pull_request` for PR babysitting.
