#!/usr/bin/env bash
set -euo pipefail

VERSION_ARG="${1:-}"

if [[ "${VERSION_ARG}" == "-h" || "${VERSION_ARG}" == "--help" ]]; then
  cat <<'EOF'
Usage:
  scripts/release.sh VERSION

Example:
  scripts/release.sh 0.2.0

Notes:
  - Requires: git, zip, gh
  - Needs docs/release-notes/vVERSION.md committed: CI publishes it as the release notes.
  - Runs: make patch-check-refresh, make check, make package, creates/pushes annotated tag.
  - CI handles GitHub release creation; script uploads ZIP artifact.
EOF
  exit 0
fi

if [[ -z "$VERSION_ARG" ]]; then
  echo "Usage: scripts/release.sh VERSION" >&2
  exit 2
fi

if [[ ! "$VERSION_ARG" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "VERSION must be X.Y.Z (got: '$VERSION_ARG')" >&2
  exit 2
fi

# Mission records carry MOD_VERSION, so it must name the release being tagged.
MOD_VERSION_FILE="scripts/mods/BetterBots/BetterBots.lua"
if ! grep -qxF "local MOD_VERSION = \"$VERSION_ARG\"" "$MOD_VERSION_FILE"; then
  echo "MOD_VERSION in $MOD_VERSION_FILE does not match $VERSION_ARG; bump it and commit first." >&2
  exit 2
fi

# CI publishes this file as the GitHub release body (.github/workflows/release.yml).
RELEASE_NOTES="docs/release-notes/v$VERSION_ARG.md"
if [[ ! -s "$RELEASE_NOTES" ]]; then
  echo "Missing $RELEASE_NOTES; write the release notes for players and commit them first." >&2
  exit 2
fi

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1" >&2
    exit 2
  fi
}

# The package ZIP is built from the working tree, so untracked files count as
# dirty too: they would ship in the ZIP without being in the tagged commit.
require_clean_git() {
  local status
  if ! status="$(git status --porcelain --untracked-files=all)"; then
    echo "Cannot read git status; refusing to release." >&2
    exit 2
  fi
  if [[ -n "$status" ]]; then
    echo "Working tree is dirty (tracked, staged or untracked changes). Commit, stash or remove them before releasing." >&2
    printf '%s\n' "$status" >&2
    exit 2
  fi
}

require_cmd git
require_cmd zip
require_cmd gh

require_clean_git

TAG="v$VERSION_ARG"
PACKAGE_ASSET="BetterBots.zip"

release_exists() {
  gh release view "$TAG" >/dev/null 2>&1
}

release_asset_exists() {
  grep -qx "$PACKAGE_ASSET" < <(gh release view "$TAG" --json assets --jq '.assets[].name' 2>/dev/null)
}

echo "Release: $TAG"
echo "Running patch drift gate..."
make patch-check-refresh

echo "Running checks..."
make check

if ! git diff --quiet || ! git diff --cached --quiet; then
	echo "make check produced formatter changes. Commit them, then re-run release." >&2
	git --no-pager diff --stat >&2
	exit 2
fi

echo "Building package..."
make package

if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  tag_commit="$(git rev-parse "refs/tags/$TAG^{commit}")"
  head_commit="$(git rev-parse HEAD)"
  if [[ "$tag_commit" != "$head_commit" ]]; then
    echo "Tag $TAG already exists locally but points at $tag_commit, not HEAD ($head_commit)." >&2
    echo "Delete the stale tag (git tag -d $TAG) or check out the tagged commit, then re-run." >&2
    exit 2
  fi
  echo "Tag already exists locally at HEAD: $TAG"
else
  git tag -a "$TAG" -m "$TAG"
fi

echo "Pushing commit + tag..."
git push
git push origin "$TAG"

echo "Waiting for GitHub release to be created by CI..."
for _ in $(seq 1 12); do
  if release_exists; then
    break
  fi
  sleep 5
done

if ! release_exists; then
  echo "CI did not create release $TAG within timeout. Check the release workflow, then re-run." >&2
  exit 2
fi

echo "Waiting for $PACKAGE_ASSET from CI..."
for _ in $(seq 1 24); do
  if release_asset_exists; then
    echo "$PACKAGE_ASSET already attached by CI; skipping upload."
    echo "Done. Release: https://github.com/hummat/BetterBots/releases/tag/$TAG"
    exit 0
  fi
  sleep 5
done

echo "CI did not attach $PACKAGE_ASSET within timeout; uploading local package..."
upload_log="$(mktemp)"
if gh release upload "$TAG" "$PACKAGE_ASSET" --clobber 2>"$upload_log"; then
  rm -f "$upload_log"
elif grep -q "ReleaseAsset.name already exists" "$upload_log" && release_asset_exists; then
  echo "$PACKAGE_ASSET appeared during upload fallback; treating as success."
  rm -f "$upload_log"
else
  cat "$upload_log" >&2
  rm -f "$upload_log"
  exit 2
fi

echo "Done. Release: https://github.com/hummat/BetterBots/releases/tag/$TAG"
