#!/usr/bin/env bash
set -euo pipefail

if [[ ! ${SSH_ORIGINAL_COMMAND:-} =~ ^deploy\ ([a-f0-9]{40})$ ]]; then
  printf 'Expected deploy <40-character commit SHA>.\n' >&2
  exit 64
fi

exec /usr/bin/sudo -n /opt/movies-app/deploy/deploy.sh "${BASH_REMATCH[1]}"
