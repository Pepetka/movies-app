# Production Deployment

Docker Compose запускает API, Web и PostgreSQL. Caddy работает как системная служба.
API и Web доступны на `127.0.0.1:8080` и `127.0.0.1:3000`. PostgreSQL доступен
внутри сети Compose. Снаружи Caddy принимает HTTP/HTTPS на `80/tcp` и `443/tcp`.

## Подготовка VPS

Установите Docker Engine, Docker Compose и актуальный Caddy из официального репозитория.
Откройте в UFW `80/tcp` и `443/tcp` для сайта и проверок ACME.
Из корня репозитория на VPS установите файлы с владельцем root:

```sh
sudo install -d -m 0755 /opt/movies-app/deploy /etc/systemd/system/caddy.service.d
sudo install -d -m 0700 /var/lib/movies-deploy
sudo install -m 0644 docker-compose.yml /opt/movies-app/docker-compose.yml
sudo install -m 0755 deploy/deploy.sh deploy/ssh.sh /opt/movies-app/deploy/
sudo install -m 0644 deploy/Caddyfile /etc/caddy/Caddyfile
sudo install -m 0644 deploy/caddy.service.conf /etc/systemd/system/caddy.service.d/movies.conf
sudo systemctl daemon-reload
sudo systemctl enable --now caddy
```

Пока домен выбирается, Caddy слушает только `http://127.0.0.1:18080`.
Изменения Compose, скриптов и Caddyfile устанавливает администратор VPS.

## GitHub Actions

Релиз с тегом в `main` запускает сборку API и Web по SHA релиза.
Ручной запуск **Deploy** из `main` собирает образы без тега релиза. Флажок
`deploy` включает попытку выкладки после публикации. Оба режима используют
`PRODUCTION_DEPLOY_ENABLED` как переключатель выкладки на VPS.

У окружения `production` выберите ветку `main` в **Deployment branches and tags**.
Публичные образы из GHCR скачиваются анонимно. Для публикации сборка использует
`GITHUB_TOKEN` с разрешением `packages: write`.

| Где | Имя | Значение |
| --- | --- | --- |
| Переменная репозитория | `PRODUCTION_DEPLOY_ENABLED` | `false` до завершения первого запуска |
| Переменная `production` | `VPS_HOST` | Публичный адрес VPS |
| Переменная `production` | `VPS_PORT` | SSH-порт VPS |
| Переменная `production` | `VPS_USER` | Административный пользователь, например `super` |
| Переменная `production` | `VPS_KNOWN_HOSTS` | Строка проверенного ключа хоста в формате `known_hosts` |
| Секрет `production` | `MOVIES_DEPLOY_KEY` | Отдельный приватный SSH-ключ для деплоя |
| Переменная `production` | `SITE_URL` | `https://movies.example.com`, без завершающего слеша |

В `authorized_keys` добавьте публичный ключ деплоя с ограничением
`restrict,command="/opt/movies-app/deploy/ssh.sh"`. Скрипт принимает только
команду `deploy <SHA>` и вызывает установленный администратором скрипт.
Пользователь деплоя должен иметь право вызвать тот скрипт через `sudo -n`.

## Первый запуск после выбора домена

1. Подготовьте `/opt/movies-app/.env` по [.env.example](../.env.example) с правами
   `0600` и владельцем root. Задайте `WEB_URL` и `API_URL` с публичным HTTPS-адресом,
   пароль PostgreSQL, JWT- и cookie-секреты, настройки провайдера фильмов.
   Для нового пароля PostgreSQL используйте URL-безопасное значение.
   Переменные `GOOGLE_*` задаются при включении OAuth. В Google OAuth запишите
   callback `https://movies.example.com/api/v1/auth/oauth/google/callback`.
2. При переносе данных восстановите дамп PostgreSQL перед миграцией. Скрипт выкладки
   сначала запускает PostgreSQL, затем выполняет миграции Drizzle из выбранного образа
   API и ждёт прохождения health checks у API и Web.
3. Установите `/etc/caddy/movies.env` со значениями
   `MOVIES_SITE=movies.example.com` и `MOVIES_BIND="0.0.0.0 [::]"`.
   Направьте A-запись на VPS. AAAA-запись добавляйте при рабочем публичном IPv6.
   Выполните `sudo systemctl restart caddy` и проверьте журнал службы.
   Caddy сам выпускает и продлевает сертификат.
4. Выберите SHA опубликованной версии и выполните
   `sudo /opt/movies-app/deploy/deploy.sh <SHA>`. Проверьте сайт и
   `https://movies.example.com/api/v1/health` снаружи с проверкой доверия к сертификату.
5. Задайте `SITE_URL` и переключите `PRODUCTION_DEPLOY_ENABLED` в `true`.
   Для первого запуска через GitHub откройте **Actions → Deploy → Run workflow**,
   выберите `main` и включите `deploy`.

## Обслуживание

```sh
cd /opt/movies-app
sudo docker compose ps
sudo docker compose logs --tail=100 api web postgres
sudo journalctl -u caddy -n 100
curl -fsS http://127.0.0.1:8080/api/v1/health
```

При ошибке API проверьте журнал и окружение. Перед обновлением схемы сделайте
резервную копию PostgreSQL. Миграции генерируются из `apps/api` командой
`pnpm run db:generate` и коммитятся в `apps/api/drizzle/`.

После успешных проверок выполняется `docker image prune -af --filter label=project=movies-app`.
Очистка затрагивает неиспользуемые локальные образы приложения. Для отката запустите
тот же скрипт с предыдущим SHA, который доступен в GHCR. Последний успешно
установленный SHA находится в `/var/lib/movies-deploy/current`. Откат образов
требует совместимой схемы PostgreSQL. Миграции базы откатываются отдельно.
Для отката на новом домене выбирайте Web-образ, собранный новым workflow.
Версии, собранные с прежним `API_URL`, сохраняют его в клиентском коде.

### Административные скрипты

Локально начального администратора создаёт `pnpm run db:seed` из `apps/api`
с переменными `ADMIN_EMAIL` и `ADMIN_PASSWORD`. На VPS для назначения роли
существующему аккаунту используйте уже запущенный API:

```sh
cd /opt/movies-app
sudo docker compose exec -e ADMIN_EMAIL=user@example.com api node dist/db/grant-admin.js
```
