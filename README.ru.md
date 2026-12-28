# skills

Личная коллекция [Agent Skills](https://agentskills.io) — папок с инструкциями, скриптами и ресурсами, которые учат ИИ-агентов для кодинга (Claude Code, OpenCode и совместимые) выполнять конкретные задачи.

English version: [README.md](README.md)

## Структура

```text
skills/
├── README.md
├── README.ru.md
├── LICENSE
├── .claude-plugin/
│   └── marketplace.json   # маркетплейс плагинов Claude Code
├── .github/workflows/     # CI: проверяет каждый скилл
└── skills/
    └── <skill-name>/   # один скилл — одна папка
        ├── SKILL.md    # обязателен: YAML-frontmatter + инструкции
        ├── scripts/    # опционально: исполняемый код
        ├── references/ # опционально: документация по требованию
        └── assets/     # опционально: шаблоны, статичные файлы
```

## Скиллы

| Скилл | Описание |
|-------|----------|
| [aur-packaging](skills/aur-packaging/SKILL.md) | Пакеты Arch Linux / AUR: написание, проверка и публикация PKGBUILD по официальным гайдлайнам |
| [gitlab-ci-local](skills/gitlab-ci-local/SKILL.md) | Локальный запуск и отладка GitLab CI-пайплайна без push |
| [playwright-device-test](skills/playwright-device-test/SKILL.md) | Тестирование сайта на профилях устройств через Playwright |

## Установка

### Любой агент (skills CLI)

Универсальный установщик для 49+ агентов (OpenCode, Claude Code, Cursor, Codex, …). По умолчанию ставит в текущий проект; `-g` — глобально в домашний каталог:

```sh
npx skills add vistar/skills --skill gitlab-ci-local
# или выбрать скиллы интерактивно:
npx skills add vistar/skills
```

### OpenCode

Подключите папку `skills/` репозитория как источник в `opencode.json`:

```jsonc
{
  "skills": ["~/projects/skills/skills"]
}
```

Каждый `skills/<имя>/SKILL.md` станет скиллом с ID `<имя>`.

Или сделайте симлинк одного скилла в глобальную директорию:

```sh
ln -s ~/projects/skills/skills/<имя> ~/.config/opencode/skills/<имя>
```

### Claude Code

Установить всё одним плагином — в Claude Code:

```text
/plugin marketplace add vistar/skills
/plugin install my-skills@my-skills
```

Или симлинк (копия) папок скиллов в `~/.claude/skills/`:

```sh
ln -s ~/projects/skills/skills/<имя> ~/.claude/skills/<имя>
```

## Как писать скилл

Скилл — это папка с файлом `SKILL.md`: YAML-frontmatter плюс Markdown-тело:

```markdown
---
name: my-skill-name
description: Что делает скилл и когда его применять.
---

Инструкции для агента...
```

Правила (из [спецификации](https://agentskills.io/specification)):

- `name` — строчные буквы, цифры, дефисы; должно совпадать с именем папки; максимум 64 символа.
- `description` — максимум 1024 символа. Это единственное, что агент видит при решении, загружать ли скилл, поэтому указывайте и *что делает*, и *когда применять*, с ключевыми словами.
- Держите `SKILL.md` до ~500 строк. Подробности выносите в `references/`, код — в `scripts/`, статичные файлы — в `assets/`.
- Валидация: `skills-ref validate skills/<имя>` ([skills-ref](https://github.com/agentskills/agentskills)) или чекер этого репозитория: `python3 scripts/validate_skills.py` (CI запускает его на каждый push).

## Лицензия

[MIT](LICENSE)

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=vistar/skills&type=Date)](https://star-history.com/#vistar/skills&Date)

