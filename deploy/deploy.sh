#!/usr/bin/env bash
set -euo pipefail

tag=${1:-}
if [[ $# != 1 || ! $tag =~ ^[a-f0-9]{40}$ ]]; then
  printf 'Usage: %s <40-character commit SHA>\n' "$0" >&2
  exit 64
fi

cd /opt/movies-app
if [[ ! -s .env ]]; then
  printf 'Create /opt/movies-app/.env before deploying.\n' >&2
  exit 78
fi

state_dir=/var/lib/movies-deploy
exec 9>"$state_dir/lock"
flock 9
export IMAGE_TAG="$tag"

docker compose config --quiet
docker compose pull api web
docker compose up --wait --wait-timeout 90 postgres
docker compose run --rm -T --interactive=false --no-deps api node dist/db/migrate.js
docker compose up --wait --wait-timeout 90 --remove-orphans api web

pending=$(mktemp "$state_dir/current.XXXXXXXX")
printf '%s\n' "$tag" >"$pending"
mv -f -- "$pending" "$state_dir/current"

docker image prune -af --filter label=project=movies-app
