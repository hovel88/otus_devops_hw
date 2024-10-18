#!/bin/bash
set -o nounset -o pipefail -o errexit

# Загружаем переменные окружения из .env
set -o allexport
source "$(dirname "$0")/files/.env"
set +o allexport

exec ansible-playbook "$@"
