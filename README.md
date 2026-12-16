# setup-gomagi

[![Test](https://github.com/nao1215/setup-gomagi/actions/workflows/test.yml/badge.svg)](https://github.com/nao1215/setup-gomagi/actions/workflows/test.yml)
[![Gitleaks](https://github.com/nao1215/setup-gomagi/actions/workflows/gitleaks.yml/badge.svg)](https://github.com/nao1215/setup-gomagi/actions/workflows/gitleaks.yml)
[![Trivy](https://github.com/nao1215/setup-gomagi/actions/workflows/trivy.yml/badge.svg)](https://github.com/nao1215/setup-gomagi/actions/workflows/trivy.yml)
[![License](https://img.shields.io/github/license/nao1215/setup-gomagi)](./LICENSE)

GitHub Action to install the [gomagi](https://github.com/nao1215/gomagi) mutation testing CLI.

It downloads a prebuilt release binary instead of building from source, so your workflows skip `go install`. Works on Linux, macOS, and Windows (amd64 / arm64). gomagi runs your tests with the go command, so set up Go as well.

## Quick start

```yaml
- uses: actions/setup-go@v6
  with:
    go-version-file: go.mod
- uses: nao1215/setup-gomagi@v0
- run: gomagi run ./...
```

`gomagi` is now on `PATH`.

## Pin a version

```yaml
- uses: nao1215/setup-gomagi@v0
  with:
    version: v0.1.0 # default: latest
```

For reproducible CI, pin an exact version instead of `latest`, so a new gomagi release cannot change what your workflow installs. The version numbers on this page are examples: gomagi has not published a release yet.

The version must be `latest`, `vX.Y.Z` or `X.Y.Z` (a pre-release suffix such as `-rc.1` is allowed). Anything else, such as `V0.1.0` or `0.1`, fails the step before any download.

## Inputs

| Name                 | Default               | Description                                                        |
| -------------------- | --------------------- | ------------------------------------------------------------------ |
| `version`            | `latest`              | Release to install: `latest`, `v0.1.0`, or `0.1.0`.                |
| `github-token`       | `${{ github.token }}` | Token for API requests / downloads (avoids rate limiting).         |
| `install-dir`        | `$HOME/.gomagi/bin`   | Where to install the binary. Added to `PATH`.                      |
| `verify-checksum`    | `true`                | Verify the archive against `checksums.txt` (SHA-256).              |
| `verify-attestation` | `false`               | Verify build provenance with `gh attestation verify` (opt-in).     |
| `add-to-path`        | `true`                | Add the install directory to `PATH`. Set `false` for outputs only. |

The boolean inputs accept `true`/`false`, `yes`/`no`, `on`/`off` and `1`/`0` in any letter case. Any other value, such as `ture`, fails the step before any download.

## Outputs

| Name          | Description                               |
| ------------- | ----------------------------------------- |
| `version`     | Installed version (e.g. `v0.1.0`).        |
| `bin-path`    | Absolute path to the `gomagi` binary.     |
| `install-dir` | Directory the binary was installed into.  |

## Comment on the pull request

`nao1215/setup-gomagi/comment` posts the Markdown report gomagi writes with `--output report.md` on the pull request. Each later run rewrites that comment instead of adding one, since the report starts with `<!-- gomagi -->`. Run it with `if: always()`, so the comment also comes when the score is below `--min-score` and gomagi fails the step.

```yaml
permissions:
  contents: read
  pull-requests: write
steps:
  - uses: actions/checkout@v7
    with:
      fetch-depth: 0
  - uses: actions/setup-go@v7
    with:
      go-version-file: go.mod
  - uses: nao1215/setup-gomagi@v0
  - run: gomagi run --diff "origin/${{ github.base_ref }}" --min-score 80 --output report.md ./...
  - uses: nao1215/setup-gomagi/comment@v0
    if: always()
```

It never fails the job: a missing report or a comment it cannot write is a warning. It posts nothing outside a pull request, on a pull request from a fork, whose token cannot write, or for a commit that is no longer the head of the pull request, so a slow older run does not replace a newer verdict. gomagi writes the same report to the job summary in every case.

| Input          | Default               | Description                                               |
| -------------- | --------------------- | --------------------------------------------------------- |
| `report`       | `report.md`           | The report gomagi wrote with `--output`.                  |
| `github-token` | `${{ github.token }}` | Token that may write pull request comments.               |

Its output `comment-url` is the URL of the comment, or empty when it posted none.

## Verification behavior

The action fails (rather than silently continuing) when a verification you enabled cannot be completed:

- `verify-checksum: true` (default): the install fails if `checksums.txt` cannot be downloaded, if the archive is missing from it, or if the SHA-256 does not match. Set `verify-checksum: false` to skip the check entirely.
- `verify-attestation: true`: the install fails if the `gh` CLI is unavailable, if neither `GH_TOKEN` nor `GITHUB_TOKEN` is set, or if `gh attestation verify` fails. It is opt-in and skipped by default.

The action derives release asset names (`gomagi_<version>_<os>_<arch>.<ext>`) from gomagi's [goreleaser](https://goreleaser.com/) config. If gomagi's release naming changes, this action must be updated to match.

## Maintainer release flow

When you want to cut a new release:

1. Run the `PrepareRelease` workflow from the Actions tab with `vX.Y.Z` (or `X.Y.Z`).
1. Open the draft GitHub release it creates and publish it.
1. After publish, `SyncReleaseTags` automatically moves the floating `vX` and `vX.Y` tags (for example `v0` and `v0.1`) to that release.

That keeps the floating tags current while preserving the immutable full release tag (`v0.1.1`, `v0.1.2`, ...).

## Testing

| Technique | Bug class caught here |
|---|---|
| [Version input boundaries](scripts/version_test.sh) | `latest`, empty, whitespace, `v`-less and pre-release inputs resolving to the wrong tag |
| [Boolean input spelling](scripts/bool_input_test.sh) | `True`, `FALSE`, `yes`, `0`, empty and whitespace read as the wrong value, and typos such as `ture` silently turning a check off |
| [Installs from a local release](scripts/install_test.sh) | Asset naming, extraction, outputs, `PATH` handling, checksum mismatches and missing releases, without the network |
| [Pull request comments](scripts/comment_test.sh) | A second comment instead of a rewrite, an older run replacing a newer verdict, comments on forks or pushes, and a failed comment failing the job |
| [Release tag normalization](scripts/release_meta_test.sh) | Floating `vX` / `vX.Y` tags computed from a malformed release tag |
| [Real-runner installs](.github/workflows/test.yml) | Asset naming, extraction, checksum and `PATH` breakage on Linux, macOS and Windows (amd64 / arm64), pinned versions installing something else, and a missing release passing silently |

## License

[MIT](./LICENSE) © CHIKAMATSU Naohiro
