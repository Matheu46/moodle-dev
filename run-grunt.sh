#!/bin/bash

# Helper script to run Moodle's Grunt using a Node 22 Docker container
# This guarantees that you don't need to update Node.js on your local machine.

MOODLE_DIR="$HOME/moodle-dev/moodle"
IMAGE_NAME="node:22"

echo "Usando o Moodle Grunt via Docker ($IMAGE_NAME)..."

# If node_modules doesn't exist or is empty, run npm install first
if [ ! -d "$MOODLE_DIR/node_modules" ] || [ -z "$(ls -A "$MOODLE_DIR/node_modules" 2>/dev/null)" ]; then
    echo "Baixando as dependências do Node.js (Isso pode demorar um pouco na primeira vez)..."
    docker run --rm -v "$MOODLE_DIR:/moodle" -w /moodle $IMAGE_NAME npm install
fi

cd "$MOODLE_DIR"
if git ls-tree HEAD public 2>/dev/null | grep -q tree; then
    WEBROOT_REL="public"
    WEBROOT="$MOODLE_DIR/public"
else
    WEBROOT_REL=""
    WEBROOT="$MOODLE_DIR"
fi

# Build dynamic volumes for all external plugins and prepare to hide symlinks
VOLUMES="-v $MOODLE_DIR:/moodle"
SYMLINKS_TO_RESTORE=()

for plugin in $HOME/moodle-dev/meus-plugins/*; do
    if [ -d "$plugin" ]; then
        plugin_name=$(basename "$plugin")
        plugin_type="${plugin_name%%_*}"
        plugin_subname="${plugin_name#*_}"

        # Ignora plugins desativados para evitar que o Docker crie pastas vazias para eles
        if [ -f "$plugin/.disabled" ] || [ -f "$plugin/.ignore" ]; then
            continue
        fi
        
        if [ "$plugin_type" != "$plugin_name" ]; then
            case "$plugin_type" in
                "local")   target_dir="local" ;;
                "mod")     target_dir="mod" ;;
                "block")   target_dir="blocks" ;;
                "theme")   target_dir="theme" ;;
                "format")  target_dir="course/format" ;;
                "enrol")   target_dir="enrol" ;;
                "auth")    target_dir="auth" ;;
                "tool")    target_dir="admin/tool" ;;
                "report")  target_dir="report" ;;
                "qtype")   target_dir="question/type" ;;
                "contenttype") target_dir="contentbank/contenttype" ;;
                "h5plib")      target_dir="h5p/h5plib" ;;
                *)         continue ;;
            esac
            
            moodle_target="$WEBROOT/$target_dir/$plugin_subname"
            if [ -n "$WEBROOT_REL" ]; then
                docker_target="/moodle/$WEBROOT_REL/$target_dir/$plugin_subname"
            else
                docker_target="/moodle/$target_dir/$plugin_subname"
            fi
            
            # If it's a symlink, remove it temporarily so Docker mounts a real directory
            if [ -L "$moodle_target" ]; then
                rm "$moodle_target"
                SYMLINKS_TO_RESTORE+=("$plugin|$moodle_target")
            fi
            
            VOLUMES="$VOLUMES -v $plugin:$docker_target"
        fi
    fi
done

# Trap to ensure symlinks are restored even if the user presses Ctrl+C
restore_symlinks() {
    for entry in "${SYMLINKS_TO_RESTORE[@]}"; do
        source="${entry%%|*}"
        target="${entry##*|}"
        # If Docker created it as root, remove it using Docker
        if [ -d "$target" ]; then
            docker run --rm -v "$MOODLE_DIR:/moodle" alpine rm -rf "/moodle/${target#$MOODLE_DIR/}" 2>/dev/null || rm -rf "$target" 2>/dev/null
        fi
        ln -s "$source" "$target"
    done
}
trap restore_symlinks EXIT

# Pass any arguments provided to grunt (e.g., amd, watch)
# Pass any arguments provided to grunt (e.g., amd, watch)
if [ $# -eq 0 ]; then
    echo "Executando: npx grunt amd (padrão)"
    docker run --rm $VOLUMES -w /moodle $IMAGE_NAME npx grunt amd
else
    # Intercepta os argumentos para corrigir o caminho --root se necessário (Moodle 5.x)
    ARGS=()
    for arg in "$@"; do
        if [[ "$arg" == --root=* ]]; then
            ROOT_VAL="${arg#*=}"
            if [ -n "$WEBROOT_REL" ] && [[ "$ROOT_VAL" != "$WEBROOT_REL/"* ]]; then
                arg="--root=$WEBROOT_REL/$ROOT_VAL"
                echo "-> Corrigindo caminho --root para: $arg (Moodle usa diretório $WEBROOT_REL)"
            fi
        fi
        ARGS+=("$arg")
    done

    echo "Executando: npx grunt ${ARGS[@]}"
    if [ "$1" = "watch" ]; then
        docker run -it --rm $VOLUMES -w /moodle $IMAGE_NAME npx grunt "${ARGS[@]}"
    else
        docker run --rm $VOLUMES -w /moodle $IMAGE_NAME npx grunt "${ARGS[@]}"
    fi
fi
