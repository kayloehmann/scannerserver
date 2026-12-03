# ScannerServer on Gitea Actions

Gitea Actions runs the Linux Swift 6.3.2 suite with native document processing tools on pull requests, pushes to `main` and `development`, and tags. A passing `main` or tag run then builds and exercises both Linux images with the existing HTTP smoke test.

The `scannerserver-build` runner is repository-scoped on Mac Studio. It uses the dedicated `colima-scannerserver-ci` Docker context. The VM has no host filesystem mounts. The runner mounts only the Docker socket inside that VM. Keep this runner separate from the shared Actions runners and keep external pull request workflows subject to maintainer approval.

The runner daemon should use the versioned [runner configuration](../ci/scannerserver-runner.yaml) and the dedicated profile socket via `DOCKER_HOST`. The job image requires Docker with Buildx and jq. The VM must support both `linux/arm64` and `linux/amd64`.

The publish step uses the `SCANNERSERVER_REGISTRY_TOKEN` repository secret with Gitea package write permission. It uploads the two architecture manifests and verifies the OCI index before promoting a tag. Main publishes `sha-<full commit>` and `latest`. A tag run publishes the same index as its release tag. The private verification repository uses `ci-sha-<full commit>` so its builds do not change production tags.

The NAS deployment pins its own image digest. Publishing a build does not restart the scanner or change the configured deployment digest.
