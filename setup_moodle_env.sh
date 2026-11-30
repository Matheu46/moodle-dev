#!/bin/bash
set -e

echo "Setting up Moodle development environment..."

# 1. Create a base directory called moodle-dev in the home folder and navigate into it
BASE_DIR="$HOME/moodle-dev"
mkdir -p "$BASE_DIR"
cd "$BASE_DIR"

# 2. Clone the official Moodle core repository
if [ ! -d "moodle" ]; then
    echo "Cloning Moodle core repository..."
    git clone git://git.moodle.org/moodle.git moodle
else
    echo "Directory 'moodle' already exists, skipping clone."
fi

# 3. Clone the official Moodle Docker orchestration repository
if [ ! -d "moodle-docker" ]; then
    echo "Cloning Moodle Docker repository..."
    git clone https://github.com/moodlehq/moodle-docker.git moodle-docker
else
    echo "Directory 'moodle-docker' already exists, skipping clone."
fi

# 3.5 Injetar configurações customizadas do Docker
if [ -d "$BASE_DIR/custom-configs" ]; then
    echo "Copiando arquivos de configuração customizada para o moodle-docker..."
    cp -r "$BASE_DIR/custom-configs/"* "$BASE_DIR/moodle-docker/"
fi

# 4. Process all plugins inside the freelance plugins directory dynamically
PLUGINS_BASE_DIR="$BASE_DIR/meus-plugins"
mkdir -p "$PLUGINS_BASE_DIR"

echo "Executando o link dos plugins de acordo com a versão do Moodle..."
"$BASE_DIR/link-plugins.sh"

# 6. Create the start-moodle.sh helper script
START_SCRIPT="$BASE_DIR/start-moodle.sh"
echo "Creating start-moodle.sh helper script..."

cat << 'EOF' > "$START_SCRIPT"
#!/bin/bash
set -e

if [ -f "$HOME/moodle-dev/.moodle-env" ]; then
    source "$HOME/moodle-dev/.moodle-env"
fi

export MOODLE_DOCKER_WWWROOT="$HOME/moodle-dev/moodle"
export MOODLE_DOCKER_DB=pgsql
export MOODLE_DOCKER_WEB_PORT="${MOODLE_DOCKER_WEB_PORT:-0.0.0.0:8000}"
mkdir -p "$HOME/moodle-dev/moodledata/filedir" && chmod -R 777 "$HOME/moodle-dev/moodledata" 2>/dev/null || true

cd "$HOME/moodle-dev/moodle-docker"

if [ ! -f "$MOODLE_DOCKER_WWWROOT/config.php" ]; then
    echo "Creating config.php from template..."
    cp config.docker-template.php "$MOODLE_DOCKER_WWWROOT/config.php"
fi

echo "Starting Moodle Docker containers..."
bin/moodle-docker-compose up -d

echo "Setting up Moodle..."
until bin/moodle-docker-compose exec -T db pg_isready -U moodle > /dev/null 2>&1; do
    sleep 1
done
bin/moodle-docker-compose exec webserver php admin/cli/install_database.php --agree-license --fullname="Docker Moodle" --shortname="docker_moodle" --adminpass="test" --adminemail="admin@example.com"
bin/moodle-docker-compose exec webserver php admin/cli/scheduled_task.php --execute='\core\task\h5p_get_content_types_task' || true

echo "Moodle setup complete! Your site should be running."
EOF

# 7. Add executable permissions to the helper script
chmod +x "$START_SCRIPT"

echo "Setup script finished successfully!"
echo "Your Moodle development environment is ready in $BASE_DIR."
echo "To start Moodle, run: $START_SCRIPT"
