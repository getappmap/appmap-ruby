# Releasing

Releases are automatic: every push to `master` that passes the tests runs
[semantic-release](https://semantic-release.gitbook.io/), which picks the next
version from the Conventional Commits since the last tag.

1. The `release` job in `.github/workflows/ci.yml` runs semantic-release. It
   updates `CHANGELOG.md` and `lib/appmap/version.rb`, commits them to
   `master`, tags `vX.Y.Z` and creates a GitHub release. It pushes with a
   GitHub App token, so the App needs to be allowed to bypass the `master`
   branch protection.
2. Publishing the GitHub release triggers `.github/workflows/publish.yml`,
   which builds the gem and pushes it to RubyGems.org.

The release job can't publish the gem itself: only `publish.yml` has
`id-token: write`, and only it runs in the `rubygems` environment.

# Configuration

* `RELEASE_BOT_CLIENT_ID` (repository variable) and `RELEASE_BOT_PRIVATE_KEY`
  (repository secret):
  credentials of the GitHub App that semantic-release uses to push and to
  create releases.
* RubyGems.org uses [trusted publishing](https://guides.rubygems.org/trusted-publishing/),
  so there is no API key. The `appmap` gem has a trusted publisher for
  repository `getappmap/appmap-ruby`, workflow `publish.yml` and environment
  `rubygems`.
* The `rubygems` GitHub environment limits deployments to `v*` tags (for
  releases) and the `master` branch (for manual checks).

To check the trusted publisher setup without releasing, run the Publish
workflow manually on `master`: it builds the gem and exchanges the OIDC token
for a RubyGems key, but skips `gem push`.
