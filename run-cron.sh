#!/bin/bash

# Helper script to run Moodle cron in Docker
if [ -f "$HOME/moodle-dev/.moodle-env" ]; then
    source "$HOME/moodle-dev/.moodle-env"
fi

export MOODLE_DOCKER_WWWROOT="$HOME/moodle-dev/moodle"
export MOODLE_DOCKER_DB=pgsql

cd "$HOME/moodle-dev/moodle-docker"

echo "Rodando cron do Moodle via Docker..."
bin/moodle-docker-compose exec -T webserver php admin/cli/cron.php "$@"
