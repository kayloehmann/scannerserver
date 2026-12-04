#!/bin/sh
set -eu
umask 077
PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin
export PATH

profile=scannerserver-ci
base=/Users/kay/Services/scannerserver-gitea-ci
runner=/Users/kay/Services/gitea-runner/bin/gitea-runner
socket="/Users/kay/.colima/$profile/docker.sock"

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

[ "$(id -un)" = kay ] || fail "Run as kay."
[ "$(scutil --get LocalHostName)" = macstudio-ai ] || fail "Run on macstudio-ai."
cd "$base"
[ -x "$runner" ] && [ -f config.yaml ] || fail "Install the runner configuration first."
[ -s .runner ] && [ ! -L .runner ] && [ "$(stat -f '%u:%Lp' .runner)" = "$(id -u):600" ] ||
    fail "The repository runner registration must be a private regular file."

unset DOCKER_CONTEXT GITEA_RUNNER_REGISTRATION_TOKEN GITEA_RUNNER_LABELS
[ -f "/Users/kay/.colima/$profile/colima.yaml" ] || fail "Provision the dedicated Colima profile first."
if ! colima status --profile "$profile" >/dev/null 2>&1; then
    colima start --profile "$profile" --activate=false --mount none --vz-rosetta --binfmt=false
fi

colima ssh --profile "$profile" -- sh -ec '
    mounts=$(findmnt -rn -o SOURCE,TARGET,FSTYPE -t virtiofs,9p,fuse.sshfs)
    [ "$mounts" = "vz-rosetta /mnt/lima-rosetta virtiofs" ]
    grep -Fxq enabled /proc/sys/fs/binfmt_misc/rosetta
    grep -Fxq "interpreter /mnt/lima-rosetta/rosetta" /proc/sys/fs/binfmt_misc/rosetta
    if [ -f /proc/sys/fs/binfmt_misc/qemu-x86_64 ]; then
        ! grep -Fxq enabled /proc/sys/fs/binfmt_misc/qemu-x86_64
    fi
' || fail "The build VM must use Rosetta as its only AMD64 interpreter and host mount."
[ -S "$socket" ] || fail "The dedicated Docker socket is unavailable."
export DOCKER_HOST="unix://$socket"
[ "$(docker info --format '{{.Name}}')" = "colima-$profile" ] || fail "The Docker daemon belongs to a different profile."

exec "$runner" --config "$base/config.yaml" daemon
