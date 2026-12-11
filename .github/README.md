# GitHub Actions CI/CD

## Workflows

### CI Workflow (`ci.yml`)

Запускается автоматически при создании Pull Request в `main`.

**Jobs:**
- **Lint** — проверка стиля кода
- **Type Check** — проверка типов TypeScript
- **Build** — сборка приложений с Turbo cache
- **Test** — unit и e2e тесты для API

**Оптимизации:**
- pnpm cache через `actions/setup-node`
- Turbo cache для инкрементальных сборок
- Параллельное выполнение независимых jobs
- Concurrency с `cancel-in-progress` для экономии минут

### Release Workflow (`release.yml`)

Запускается при push в `main` и управляет версиями через Changesets:
- Если есть changeset-файлы — создаёт Release PR
- Если versions уже обновлены — пушит git-теги для пакетов

### Deploy Workflow (`deploy.yml`)

Собирает образы API и Web по SHA релиза и публикует их в GHCR. Ручной запуск из
`main` также поддерживается. Выкладку защищает окружение `production` и
переключатель `PRODUCTION_DEPLOY_ENABLED`.

[Настройка GitHub и подключение VPS](../docs/deployment.md#github-actions)
