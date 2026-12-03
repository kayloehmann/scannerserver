# ScannerServer on Gitea Actions

Gitea Actions runs the Linux Swift 6.3.2 suite with native document processing tools on pull requests, pushes to `main` and `development`, and tags. A passing `main` or tag run then builds and exercises both Linux images with the existing HTTP smoke test.

The `scannerserver-build` runner is repository-scoped on Mac Studio. It uses the dedicated `colima-scannerserver-ci` Docker context. The VM has no host filesystem mounts. The runner mounts only the Docker socket inside that VM. Keep this runner separate from the shared Actions runners and keep external pull request workflows subject to maintainer approval.

On Mac Studio, put the versioned [runner configuration](../ci/scannerserver-runner.yaml) and [launcher](../ci/run-gitea-build-runner.sh) in `/Users/kay/Services/scannerserver-gitea-ci` as `config.yaml` and `run.sh`. Register the runner for `kay/scannerserver` in that directory, keep its `.runner` file private, and load the [LaunchAgent](../ci/ai.macstudio.scannerserver-gitea-runner.plist) in Kay's login session. The launcher checks the dedicated socket and verifies that the VM has no host mounts. The job image requires Docker with Buildx and jq. The VM must support both `linux/arm64` and `linux/amd64`.

The publish step uses the `SCANNERSERVER_REGISTRY_TOKEN` repository secret with Gitea package write permission. It uploads the two architecture manifests and verifies the OCI index before promoting a tag. Main publishes `sha-<full commit>` and `latest`. A tag run publishes the same index as its release tag. Pushes to the private verification repository run tests and build both images. Dispatch its workflow manually when the registry has capacity. That run publishes `ci-sha-<full commit>`.

The NAS deployment pins its own image digest. Publishing a build does not restart the scanner or change the configured deployment digest.
