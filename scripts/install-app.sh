#!/bin/zsh
set -eu

cd -- "${0:A:h}/.."
zsh scripts/build-app.sh

app="/Applications/RESTmate.app"
staging_dir=$(mktemp -d /Applications/.RESTmate-install.XXXXXXXX)
candidate="$staging_dir/RESTmate.app"
backup="$staging_dir/previous.app"

cleanup() {
    if [[ -e "$backup" && ! -e "$app" ]]; then
        if ! mv -- "$backup" "$app"; then
            printf 'Could not restore the previous app at %s\n' "$backup" >&2
            return 1
        fi
    fi
    rm -rf -- "$staging_dir"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

ditto dist/RESTmate.app "$candidate"
codesign --verify --strict "$candidate"

running_app='^/Applications/RESTmate\.app/Contents/MacOS/RESTmate( |$)'
if pgrep -f "$running_app" >/dev/null; then
    osascript -e 'tell application id "local.RESTmate" to quit'
    for attempt in {1..50}; do
        if ! pgrep -f "$running_app" >/dev/null; then
            break
        fi
        sleep 0.2
    done
    if pgrep -f "$running_app" >/dev/null; then
        printf 'RESTmate is still running. Quit it and try again.\n' >&2
        exit 1
    fi
fi

if [[ -e "$app" ]]; then
    mv -- "$app" "$backup"
fi
mv -- "$candidate" "$app"
if ! codesign --verify --strict "$app"; then
    mv -- "$app" "$candidate"
    exit 1
fi

printf 'Installed %s\n' "$app"
