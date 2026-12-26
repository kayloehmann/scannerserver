#!/usr/bin/env bash
set -euo pipefail
umask 077
registry=gitea.loehmann.synology.me
repository="$registry/kay/scannerserver"
revision=${GITHUB_SHA:?}
[[ $revision =~ ^[0-9a-f]{40}$ && $(git rev-parse HEAD) == "$revision" ]]
[[ $GITHUB_SERVER_URL == "https://$registry" && $GITHUB_REPOSITORY == kay/scannerserver ]]
[[ $(uname -m) == aarch64 ]]
case "$GITHUB_REF" in
  refs/heads/main) alias_tag=latest ;;
  refs/tags/*)
    alias_tag=${GITHUB_REF#refs/tags/}
    [[ $alias_tag =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$ && $alias_tag != latest && $alias_tag != sha-* && $alias_tag != ci-sha-* ]] ;;
  *) exit 1 ;;
esac
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
archive="docker-archive:$PWD/runtime.tar"
verify() {
  skopeo inspect --config "$1" | jq -e --arg rev "$revision" '
    .os == "linux" and .architecture == "arm64" and
    .config.Labels["org.opencontainers.image.revision"] == $rev'
}
case "${1:-}" in
  build)
    printf '%s\n' "${BUILD_KEY:?}" > "$work/key"
    printf '%s\n' "${BUILD_HOST_KEY:?}" > "$work/known"
    unset BUILD_KEY
    ssh -T -o ConnectTimeout=10 -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes \
      -o UserKnownHostsFile="$work/known" -i "$work/key" kay@"${BUILD_HOST_KEY%% *}" \
      "$revision" "$GITHUB_REF" > runtime.tar
    verify "$archive" ;;
  publish)
    [[ $GITHUB_EVENT_NAME == push || $GITHUB_EVENT_NAME == workflow_dispatch ]]
    verify "$archive"
    export REGISTRY_AUTH_FILE="$work/auth.json"
    printf '%s' "${SCANNERSERVER_REGISTRY_TOKEN:?}" | skopeo login --username kay --password-stdin "$registry"
    unset SCANNERSERVER_REGISTRY_TOKEN
    target="docker://$repository:sha-$revision"
    skopeo copy "$archive" "$target"
    verify "$target"
    skopeo copy --preserve-digests "$target" "docker://$repository:$alias_tag"
    verify "docker://$repository:$alias_tag" ;;
  *) exit 2 ;;
esac
