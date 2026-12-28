# skills

Personal collection of [Agent Skills](https://agentskills.io) — folders of instructions, scripts and resources that teach AI coding agents (Claude Code, OpenCode, and compatible agents) how to perform specific tasks.

Русская версия: [README.ru.md](README.ru.md)

## Layout

```text
skills/
├── README.md
├── README.ru.md
├── LICENSE
├── .claude-plugin/
│   └── marketplace.json   # Claude Code plugin marketplace
├── .github/workflows/     # CI: validates every skill
└── skills/
    └── <skill-name>/   # one folder per skill
        ├── SKILL.md    # required: YAML frontmatter + instructions
        ├── scripts/    # optional: executable code
        ├── references/ # optional: docs loaded on demand
        └── assets/     # optional: templates, static files
```

## Skills

| Skill | Description |
|-------|-------------|
| [aur-packaging](skills/aur-packaging/SKILL.md) | Package software for Arch Linux / AUR: write, audit and publish PKGBUILDs per the official guidelines |
| [gitlab-ci-local](skills/gitlab-ci-local/SKILL.md) | Test and debug a GitLab CI pipeline locally instead of pushing and waiting |
| [playwright-device-test](skills/playwright-device-test/SKILL.md) | Test any website on device profiles with Playwright device emulation |

## Install

### Any agent (skills CLI)

Universal installer supporting 49+ agents (OpenCode, Claude Code, Cursor, Codex, …). Installs into the current project by default; `-g` for user-wide:

```sh
npx skills add vistar/skills --skill gitlab-ci-local
# or pick skills interactively:
npx skills add vistar/skills
```

### OpenCode

Register the repo's `skills/` directory as a source in `opencode.json`:

```jsonc
{
  "skills": ["~/projects/skills/skills"]
}
```

Every `skills/<name>/SKILL.md` becomes a skill with ID `<name>`.

Or symlink a single skill into the global directory:

```sh
ln -s ~/projects/skills/skills/<name> ~/.config/opencode/skills/<name>
```

### Claude Code

Install everything as one plugin — in Claude Code:

```text
/plugin marketplace add vistar/skills
/plugin install my-skills@my-skills
```

Or symlink (or copy) skill folders into `~/.claude/skills/`:

```sh
ln -s ~/projects/skills/skills/<name> ~/.claude/skills/<name>
```

## Writing a skill

A skill is a folder with a `SKILL.md` file — YAML frontmatter plus a Markdown body:

```markdown
---
name: my-skill-name
description: What this skill does and when to use it.
---

Instructions for the agent...
```

Rules (from the [specification](https://agentskills.io/specification)):

- `name` — lowercase letters, digits, hyphens; must match the folder name; max 64 chars.
- `description` — max 1024 chars. It is the only thing the agent sees when deciding whether to load the skill, so say both *what it does* and *when to use it*, with keywords.
- Keep `SKILL.md` under ~500 lines. Move details into `references/`, runnable code into `scripts/`, static files into `assets/`.
- Validate: `skills-ref validate skills/<name>` ([skills-ref](https://github.com/agentskills/agentskills)), or this repo's own checker: `python3 scripts/validate_skills.py` (CI runs it on every push).

## License

[MIT](LICENSE)

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=vistar/skills&type=Date)](https://star-history.com/#vistar/skills&Date)

