#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Builds the signed apt and dnf repository served at packages.kosmicapps.com.
#
# Usage: build-repository.sh PACKAGES_DIR OUTPUT_DIR
#   PACKAGES_DIR holds the .deb and .rpm files to publish (the .rpm files already signed).
#   OUTPUT_DIR is created, and must not exist yet.
# Environment:
#   SIGNING_KEY      the fingerprint of the signing key, in the gpg keyring ($GNUPGHOME)
#   PASSPHRASE_FILE  optional: a file holding the key's passphrase
# Needs apt-ftparchive (apt-utils), createrepo_c, gpg and gpgv.
set -euo pipefail

packages=$(realpath "$1")
output=$2
: "${SIGNING_KEY:?Set SIGNING_KEY to the fingerprint of the signing key.}"
here=$(dirname "$(realpath "$0")")
root=$(dirname "$here")

if [[ -e "$output" ]]; then
    echo "$output already exists." >&2
    exit 1
fi
shopt -s nullglob
debs=("$packages"/*.deb)
rpms=("$packages"/*.rpm)
if (( ${#debs[@]} == 0 || ${#rpms[@]} == 0 )); then
    echo "No .deb or no .rpm files in $packages." >&2
    exit 1
fi

gpg_sign() {
    gpg --batch --yes --pinentry-mode loopback \
        ${PASSPHRASE_FILE:+--passphrase-file "$PASSPHRASE_FILE"} \
        --local-user "$SIGNING_KEY" --digest-algo SHA512 "$@"
}

mkdir -p "$output"
output=$(realpath "$output")

# The public key and the files that point a system at the repository. The .deb and .rpm install the
# same two files, so adding the repository by hand first and installing the package later agree.
gpg --armor --export "$SIGNING_KEY" > "$output/kosmicapps.asc"
"$here/apt-source.sh" "$output/kosmicapps.asc" > "$output/kosmicapps.sources"
cp "$root/kosmicapps.repo" "$output/kosmicapps.repo"
cp "$root/index.html" "$output/index.html"
# What this was built from, so the daily run can tell whether anything is new.
(cd "$packages" && sha256sum -- *.deb) > "$output/packages.txt"

# apt: one suite, "stable", for every supported system.
deb="$output/deb"
for file in "${debs[@]}"; do
    name=$(basename "$file")
    name=${name%%_*}
    mkdir -p "$deb/pool/main/${name:0:1}/$name"
    cp "$file" "$deb/pool/main/${name:0:1}/$name/"
done
(
    cd "$deb"
    for arch in amd64 arm64; do
        dir=dists/stable/main/binary-$arch
        mkdir -p "$dir"
        apt-ftparchive --arch "$arch" packages pool > "$dir/Packages"
        gzip -9kn "$dir/Packages"
    done
    apt-ftparchive \
        -o APT::FTPArchive::Release::Origin=KosmicApps \
        -o APT::FTPArchive::Release::Label=KosmicApps \
        -o APT::FTPArchive::Release::Suite=stable \
        -o APT::FTPArchive::Release::Codename=stable \
        -o "APT::FTPArchive::Release::Architectures=amd64 arm64" \
        -o APT::FTPArchive::Release::Components=main \
        -o "APT::FTPArchive::Release::Description=Apps for the COSMIC desktop" \
        release dists/stable > Release.tmp
    mv Release.tmp dists/stable/Release
    gpg_sign --clearsign --output dists/stable/InRelease dists/stable/Release
    gpg_sign --armor --detach-sign --output dists/stable/Release.gpg dists/stable/Release
)

# dnf and zypper: one repository holding both architectures.
rpm="$output/rpm"
mkdir -p "$rpm"
cp "${rpms[@]}" "$rpm/"
createrepo_c --quiet "$rpm"
gpg_sign --armor --detach-sign --output "$rpm/repodata/repomd.xml.asc" "$rpm/repodata/repomd.xml"

# Check every signature against the exported public key alone.
keyring=$(mktemp)
trap 'rm -f "$keyring"' EXIT
gpg --dearmor < "$output/kosmicapps.asc" > "$keyring"
gpgv --keyring "$keyring" "$deb/dists/stable/InRelease"
gpgv --keyring "$keyring" "$deb/dists/stable/Release.gpg" "$deb/dists/stable/Release"
gpgv --keyring "$keyring" "$rpm/repodata/repomd.xml.asc" "$rpm/repodata/repomd.xml"

# GitHub Pages takes at most 1 GB.
size=$(du -sm "$output" | cut -f1)
echo "Size: $size MB"
if (( size > 950 )); then
    echo "Too big for GitHub Pages." >&2
    exit 1
fi

echo "Repository written to $output:"
(cd "$output" && find . -type f | sort)
