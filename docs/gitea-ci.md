# ScannerServer on Gitea Actions

Gitea Actions runs the Linux Swift 6.3.2 suite with native document processing tools on pull requests, pushes to `main` and `development`, and tags. A passing `main` or tag run builds the NAS image for `linux/amd64` and exercises it with the HTTP smoke test.

The `scannerserver-build` runner is repository-scoped on Mac Studio. It uses the dedicated `colima-scannerserver-ci` Docker context with Rosetta for AMD64. The VM shares only the Rosetta system runtime with macOS. The job receives the Docker socket inside that VM. Keep this runner separate from the shared Actions runners and keep external pull request workflows subject to maintainer approval.

On Mac Studio, put the versioned [runner configuration](../ci/scannerserver-runner.yaml) and [launcher](../ci/run-gitea-build-runner.sh) in `/Users/kay/Services/scannerserver-gitea-ci` as `config.yaml` and `run.sh`. Register the runner for `kay/scannerserver` in that directory, keep its `.runner` file private, and load the [LaunchAgent](../ci/ai.macstudio.scannerserver-gitea-runner.plist) in Kay's login session. The launcher validates the Rosetta interpreter and the dedicated Docker socket. The job image requires Docker with Buildx and jq.

The publish step uses the `SCANNERSERVER_REGISTRY_TOKEN` repository secret with Gitea package write permission. It checks the registry image's architecture and source revision before promoting a tag. Main publishes `sha-<full commit>` and `latest`. A tag run publishes the same image as its release tag. Pushes to the private verification repository run Swift tests and the AMD64 build. Dispatch its workflow manually when the registry has capacity. That run publishes `ci-sha-<full commit>`.

The NAS deployment pins its own image digest. Publishing a build does not restart the scanner or change the configured deployment digest.
