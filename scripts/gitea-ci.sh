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
architectures=(arm64 amd64)

case "${1:-}" in
    build)
        version="$(./scripts/git_commit_version.sh "$revision")"
        for arch in "${architectures[@]}"; do
            emulation=()
            qemu_cpu=""
            if [[ "$arch" == amd64 ]]; then
                qemu_cpu=max
                emulation=(--build-arg "QEMU_CPU=$qemu_cpu" --build-arg SWIFTPM_MAX_CONCURRENT_OPERATIONS=1)
            fi
            docker buildx build --platform "linux/$arch" --load \
                "${emulation[@]}" \
                --build-arg "VCS_REF=$revision" \
                --build-arg "SCANNERSERVER_VERSION=$version" \
                --tag "$local_image-$arch" .
            test "$(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$local_image-$arch")" = "linux/$arch"
            DOCKER_DEFAULT_PLATFORM="linux/$arch" \
                CONTAINER_COMMAND=docker \
                SCANNERSERVER_SMOKE_QEMU_CPU="$qemu_cpu" \
                SCANNERSERVER_SMOKE_HOST=host.docker.internal \
                SCANNERSERVER_SMOKE_USE_DOCKER_VOLUMES=1 \
                SCANNERSERVER_EXPECTED_VERSION="$version" \
                ./scripts/smoke_swift_container.sh "$local_image-$arch"
            printf 'Runtime smoke passed for linux/%s\n' "$arch"
        done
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

        for arch in "${architectures[@]}"; do
            docker tag "$local_image-$arch" "$repository:$tag-$arch"
            docker push "$repository:$tag-$arch"
        done
        docker buildx imagetools create --tag "$repository:$tag" \
            "$repository:$tag-arm64" "$repository:$tag-amd64"
        docker buildx imagetools inspect --raw "$repository:$tag" |
            jq -e '([.manifests[]
                | select(.annotations["vnd.docker.reference.type"] != "attestation-manifest")
                | .platform | .os + "/" + .architecture] | sort) == ["linux/amd64", "linux/arm64"]'
        if [[ "$GITHUB_REPOSITORY" == kay/scannerserver && "$GITHUB_REF" == refs/heads/main ]]; then
            docker buildx imagetools create --tag "$repository:latest" "$repository:$tag"
        elif [[ -n "$release_tag" ]]; then
            docker buildx imagetools create --tag "$repository:$release_tag" "$repository:$tag"
        fi
        printf 'Published %s\n' "$repository:$tag"
        ;;
    *) printf 'Usage: %s build|publish\n' "$0" >&2; exit 2 ;;
esac
