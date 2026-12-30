# KosmicApps packages

Builds the signed apt and dnf repository at <https://packages.kosmicapps.com>, which delivers every
[KosmicApps](https://kosmicapps.com) app and its updates.

Once a day, and whenever it's started by hand, the `publish.yml` workflow:

1. downloads the packages from each app's latest GitHub release and checks their checksums;
2. signs the `.rpm` files and builds the repository;
3. installs every app from it on clean systems;
4. puts it live with GitHub Pages, only if all of that worked.

The daily run stops after step 1 if there's nothing new. To publish a release straight away, run
`gh workflow run publish.yml -R KosmicApps/packages`. Add `-f trial=true` to build and test with a
throwaway key and publish nothing.

GitHub switches off daily runs after 60 days without a change to this repository. It sends an email
first, and running the workflow by hand still works.

## Adding an app

Add a line to `apps.txt`. The app's release needs a `.deb`, an `.rpm` and a `SHA256SUMS` file. Its
packages should also add this repository when they're installed: copy `packaging/deb`,
`packaging/rpm` and the repository files from one of the other apps.

## The signing key

The public key is `kosmicapps.asc`, fingerprint `1BFD A262 1E66 268C C40B 5897 99E9 2300 A7CC 54AC`.
The private key and its passphrase are the secrets `PACKAGE_SIGNING_KEY` and
`PACKAGE_SIGNING_PASSPHRASE` in the `release` environment.
