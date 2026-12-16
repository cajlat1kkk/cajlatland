#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
mkdir -p dist
work=$(mktemp -d dist/.build.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
version=${RELEASE_TAG:-$(git describe --tags --always --dirty 2>/dev/null || printf unknown)}
epoch=$(git log -1 --format=%ct 2>/dev/null || printf 0)
printf '%s\n' "$version" > "$work/.cajlatland-version"
tar --sort=name --mtime="@$epoch" --numeric-owner --owner=0 --group=0 \
    --exclude=__pycache__ --exclude='*.pyc' --exclude=target \
    -cf - LICENSE README.md docs install.sh setup home packages system \
    -C "$work" .cajlatland-version | gzip -n > "$work/data"
digest=$(sha256sum "$work/data")
sed "s/PAYLOAD_SHA256/${digest%% *}/" packaging/launcher.sh > "$work/cajlatland.run"
cat "$work/data" >> "$work/cajlatland.run"
chmod 755 "$work/cajlatland.run"
mv -f -- "$work/cajlatland.run" dist/cajlatland.run
