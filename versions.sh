#!/bin/bash

set -Eeuo pipefail

cd "$(dirname "$(readlink -f "$BASH_SOURCE")")"

olderVersions=(
	10.0
)

releaseServer='https://s.espocrm.com/release'

config='{
	"phpVersion": "8.4",
	"variantList": [ "apache", "fpm", "fpm-alpine" ],
	"architectures": {
		"apache": "amd64, i386, arm32v5, arm32v7, arm64v8",
		"fpm": "amd64, i386, arm32v5, arm32v7, arm64v8",
		"fpm-alpine": "amd64, i386, arm32v6, arm32v7, arm64v8"
	},
	"distributions": {
		"apache": "apache-trixie",
		"fpm": "fpm-trixie",
		"fpm-alpine": "fpm-alpine3.23"
	},
	"templates": {
		"apache": "debian",
		"fpm": "debian",
		"fpm-alpine": "alpine"
	}
}'

json='{}'

# usage: setVersion <release info json>
setVersion() {
	local release="$1"
	local version downloadUrl sha256 key

	version="$(jq -r '.version' <<<"$release")"
	downloadUrl="$(jq -r '.package' <<<"$release")"
	sha256="$(jq -r '.packageSha256' <<<"$release")"

	if [ -z "$version" ] || [ "$version" = "null" ] || [ -z "$sha256" ] || [ "$sha256" = "null" ]; then
		echo >&2 "error: unable to get release info"
		exit 1
	fi

	key="$(cut -d. -f1,2 <<<"$version")"

	echo >&2 "$key: $version"

	json="$(jq \
		--arg key "$key" \
		--argjson config "$config" \
		--arg version "$version" \
		--arg downloadUrl "$downloadUrl" \
		--arg sha256 "$sha256" \
		'.[$key] = $config + {
			version: $version,
			downloadUrl: $downloadUrl,
			sha256: $sha256
		}' <<<"$json")"
}

# latest
if [ -n "${1-}" ]; then
	setVersion "$(curl -fsSL "$releaseServer/info/?version=$1")"
else
	setVersion "$(curl -fsSL "$releaseServer/latest")"
fi

# older versions
for branch in "${olderVersions[@]}"; do
	lastVersion="$(curl -fsSL "$releaseServer/list/?fromVersion=$branch&toVersion=$branch" | jq -r '.toVersion')"

	if [ -z "$lastVersion" ] || [ "$lastVersion" = "null" ]; then
		echo >&2 "error: unable to find the last version of '$branch'"
		exit 1
	fi

	setVersion "$(curl -fsSL "$releaseServer/info/?version=$lastVersion")"
done

jq <<<"$json" -S . > versions.json
