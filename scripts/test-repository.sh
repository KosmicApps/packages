#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# On a clean system, adds the repository from a folder, installs every app in it together, and
# checks that the signatures are accepted. Run as root in a container.
# Usage: test-repository.sh REPOSITORY_DIR
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$1" && pwd)
apps=$(for dir in "$repo"/deb/pool/main/*/*/; do basename "$dir"; done)
echo "Apps: "$apps

if command -v apt-get >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    source=/etc/apt/sources.list.d/kosmicapps.sources
    sh "$here/apt-source.sh" "$repo/kosmicapps.asc" "file:$repo/deb" > "$source"
    apt-get update 2>&1 | tee /tmp/update.log
    if grep -E '^(W|E|Err):?' /tmp/update.log; then
        echo "apt complained about the repository." >&2
        exit 1
    fi
    cp "$source" /tmp/before
    apt-get install -y -qq --no-install-recommends $apps >/dev/null
    dpkg-query -W $apps
    # The apps leave a repository file that's already there alone.
    [ "$(cat "$source")" = "$(cat /tmp/before)" ]
elif command -v zypper >/dev/null; then
    sed "s|https://packages.kosmicapps.com|file://$repo|" "$repo/kosmicapps.repo" > /tmp/kosmicapps.repo
    zypper --non-interactive addrepo /tmp/kosmicapps.repo
    zypper --non-interactive --gpg-auto-import-keys refresh
    # KosmicWorkspace isn't tested on openSUSE.
    zypper --non-interactive install --no-recommends kosmicmail
    rpm -q kosmicmail
else
    sed "s|https://packages.kosmicapps.com|file://$repo|" "$repo/kosmicapps.repo" > /etc/yum.repos.d/kosmicapps.repo
    dnf install -y -q --setopt=install_weak_deps=False $apps >/dev/null
    rpm -q $apps
fi
echo "Passed"
