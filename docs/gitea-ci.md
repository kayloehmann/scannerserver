# ScannerServer on Gitea Actions

The repository runner on Mac Studio executes Swift 6.3.2 tests in native Linux ARM64 Kubernetes pods with libvips, Poppler and qpdf. Pull requests get no build credentials. Approve external contributions only after reviewing their workflow changes.

For main and tags the release pod requests a native ARM64 image by revision and ref. A forced SSH command verifies both against Gitea, fetches the source independently, builds with BuildKit and runs the HTTP and PDF smoke tests with nerdctl. The pod receives the tested image archive. Neither job mounts a host socket. The infrastructure repository maintains the runner, builder and pinned SSH host key setup.

The build step uses SCANNER_ARM_BUILD_KEY and SCANNER_ARM_HOST_KEY. Only the publish step receives SCANNERSERVER_REGISTRY_TOKEN. Skopeo verifies architecture and revision before publishing the commit tag and promoting latest or a release tag. The running scanner uses a separate pinned image.
