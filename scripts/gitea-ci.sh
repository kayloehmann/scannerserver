#!/usr/bin/env bash
set -euo pipefail

registry=gitea.loehmann.synology.me
repository="$registry/kay/scannerserver"
revision="${GITHUB_SHA:?missing tested commit}"
[[ "$revision" =~ ^[0-9a-f]{40}$ ]]
test "$(git rev-parse HEAD)" = "$revision"
test "${GITHUB_SERVER_URL:?missing Actions server}" = "https://$registry"
case "${GITHUB_REPOSITORY:?missing source repository}" in
    kay/scannerserver) tag="sha-$revision" ;;
    kay/scannerserver-ci-verification) tag="ci-sha-$revision" ;;
    *) exit 1 ;;
esac
local_image="scannerserver-ci:$revision"

case "${1:-}" in
    build)
        version="$(./scripts/git_commit_version.sh "$revision")"
        docker buildx build --platform linux/amd64 --provenance=false --load \
            --build-arg "VCS_REF=$revision" \
            --build-arg "SCANNERSERVER_VERSION=$version" \
            --tag "$local_image" .
        test "$(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$local_image")" = linux/amd64
        DOCKER_DEFAULT_PLATFORM=linux/amd64 \
            CONTAINER_COMMAND=docker \
            SCANNERSERVER_SMOKE_HOST=host.docker.internal \
            SCANNERSERVER_SMOKE_USE_DOCKER_VOLUMES=1 \
            SCANNERSERVER_EXPECTED_VERSION="$version" \
            ./scripts/smoke_swift_container.sh "$local_image"
        printf 'Runtime smoke passed for linux/amd64\n'
        ;;
    publish)
        [[ "${GITHUB_REF:?missing Actions ref}" == refs/heads/main || "$GITHUB_REF" == refs/tags/* ]]
        [[ "${GITHUB_EVENT_NAME:?missing Actions event}" == push || "$GITHUB_EVENT_NAME" == workflow_dispatch ]]
        release_tag=""
        if [[ "$GITHUB_REF" == refs/tags/* && "$GITHUB_REPOSITORY" == kay/scannerserver ]]; then
            release_tag="${GITHUB_REF#refs/tags/}"
            [[ "$release_tag" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$ && "$release_tag" != latest && "$release_tag" != sha-* && "$release_tag" != ci-sha-* ]]
        fi

        export DOCKER_CONFIG
        DOCKER_CONFIG="$(mktemp -d)"
        trap 'rm -rf -- "$DOCKER_CONFIG"' EXIT
        printf '%s' "${SCANNERSERVER_REGISTRY_TOKEN:?missing package credential}" |
            docker login "$registry" --username kay --password-stdin
        unset SCANNERSERVER_REGISTRY_TOKEN

        docker tag "$local_image" "$repository:$tag"
        docker push "$repository:$tag"
        docker buildx imagetools inspect --format '{{json .Image}}' "$repository:$tag" |
            jq -e --arg revision "$revision" '
                .os == "linux" and .architecture == "amd64" and
                .config.Labels["org.opencontainers.image.revision"] == $revision
            '
        if [[ "$GITHUB_REPOSITORY" == kay/scannerserver && "$GITHUB_REF" == refs/heads/main ]]; then
            docker buildx imagetools create --prefer-index=false --tag "$repository:latest" "$repository:$tag"
        elif [[ -n "$release_tag" ]]; then
            docker buildx imagetools create --prefer-index=false --tag "$repository:$release_tag" "$repository:$tag"
        fi
        printf 'Published %s\n' "$repository:$tag"
        ;;
    *) printf 'Usage: %s build|publish\n' "$0" >&2; exit 2 ;;
esac
