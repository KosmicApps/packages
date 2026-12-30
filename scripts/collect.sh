#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Downloads the packages from each app's latest release and checks them against its SHA256SUMS.
# An app with no release under its package name yet is left out.
#
# Usage: collect.sh OUTPUT_DIR
# Needs gh (with GH_TOKEN) and sha256sum.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
output=$1
mkdir -p "$output"
output=$(realpath "$output")

while read -r name repository; do
    assets=$(gh release view -R "$repository" --json assets --jq '.assets[].name' 2>/dev/null || true)
    if ! grep -qE "^${name}_.*\.deb$" <<< "$assets"; then
        echo "$name: not released yet"
        continue
    fi
    download=$(mktemp -d)
    gh release download -R "$repository" --dir "$download" \
        --pattern "${name}_*.deb" --pattern "${name}-*.rpm" --pattern SHA256SUMS
    (cd "$download" && sha256sum --check --strict --ignore-missing SHA256SUMS)
    # --ignore-missing passes over files that the list doesn't mention, so look for each one.
    for file in "$download"/*.deb "$download"/*.rpm; do
        grep -qF "$(basename "$file")" "$download/SHA256SUMS"
        mv "$file" "$output/"
    done
    rm -r "$download"
done < <(grep -vE '^(#|$)' "$here/../apps.txt")

if ! ls "$output"/*.deb >/dev/null 2>&1; then
    echo "No app has been released yet." >&2
    exit 1
fi
