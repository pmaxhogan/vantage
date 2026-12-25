#!/usr/bin/env bash
#
# resolve-versions.sh - work out which upstream patch versions to build with and
# whether a build is even needed (skip logic). State is the latest release, not
# a committed file: skip logic reads the newest build release's built-versions.json
# manifest asset, never a state file in the tree.
#
# Resolves:
#   - anddea channel      = latest release on ANDDEA_REPO (+ its .reseam bundle
#                           URL), or the local bundle named by ANDDEA_BUNDLE
#   - morphe channel      = latest stable RELEASE on MORPHE_PATCHES_REPO (+ .mpp URL)
#   - morphe-cli          = NOT resolved here: build.sh picks it once the bundles
#                           are downloaded (setup_morphe_cli). This only reports
#                           the last release's cli as MORPHE_CLI_LAST_GOOD.
#   - NEEDS_BUILD         = true unless (both patch versions == last release's
#                           manifest, which was itself a Reseam build) and not
#                           --force
#
# Writes KEY=VALUE lines to the output file (arg 1, default build/resolved.env)
# and echoes a human summary. Requires `gh` (authenticated) and `jq`.
#
# Usage: resolve-versions.sh [OUTFILE] [--force]
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
load_build_env

OUTFILE="${1:-$VANTAGE_ROOT/build/resolved.env}"
FORCE="false"
for a in "$@"; do [ "$a" = "--force" ] && FORCE="true"; done
mkdir -p "$(dirname "$OUTFILE")"

command -v gh >/dev/null 2>&1 || die "gh CLI not found (needed for release/version resolution)"
command -v jq >/dev/null 2>&1 || die "jq not found"

# Repo for release reads: GITHUB_REPOSITORY in Actions, else VANTAGE_REPO override.
GH_REPO="${GITHUB_REPOSITORY:-${VANTAGE_REPO:-}}"

# ---- anddea: latest release (fork) or prerelease (upstream) ---------------
# The fork (pmaxhogan/revanced-patches) publishes normal releases (ANDDEA_CHANNEL
# =release); upstream anddea uses prereleases for its dev channel. Support both.
# ANDDEA_BUNDLE=<local .reseam> builds against a bundle that is not released yet.
ANDDEA_BUNDLE_URL=""
if [ -n "${ANDDEA_BUNDLE:-}" ]; then
  [ -f "$ANDDEA_BUNDLE" ] || die "ANDDEA_BUNDLE set but not found: $ANDDEA_BUNDLE"
  ANDDEA_VERSION="local-$(sha256_of "$ANDDEA_BUNDLE" | cut -c1-8)"
  log "Using local anddea bundle $ANDDEA_BUNDLE"
else
  if [ "${ANDDEA_CHANNEL:-prerelease}" = "release" ]; then
    log "Resolving latest release from $ANDDEA_REPO (baked-defaults fork) ..."
    anddea_json="$(gh api "repos/$ANDDEA_REPO/releases/latest")"
  else
    log "Resolving anddea dev prerelease from $ANDDEA_REPO ..."
    anddea_json="$(gh api "repos/$ANDDEA_REPO/releases" --paginate \
      | jq -c "[.[] | select(.prerelease==true)] | first" )"
  fi
  [ "$anddea_json" != "null" ] && [ -n "$anddea_json" ] || die "no release found on $ANDDEA_REPO"
  ANDDEA_VERSION="$(jq -r '.tag_name' <<<"$anddea_json" | sed 's/^v//')"
  ANDDEA_BUNDLE_URL="$(jq -r '.assets[] | select(.name|endswith(".reseam")) | .browser_download_url' <<<"$anddea_json" | head -1)"
  [ -n "$ANDDEA_BUNDLE_URL" ] || die "no .reseam asset on anddea release $ANDDEA_VERSION (anddea 5.0.0+ ships a Reseam bundle; an older .mpp release cannot be built by this script)"
fi
log "  anddea = $ANDDEA_VERSION"

# ---- morphe patches: latest stable release, or the pinned one -------------
# Held at 2.7.0 (2026-12-25). morphe-patches 2.8.0 renames "GmsCore support" to
# "MicroG support", needs MicroG-RE 8 (package app.morphe.android.gms) and forces
# an "app.morphe." prefix onto the clone's package, so app.vantage.youtube.morphe
# could no longer be updated in place. Unpinning is a migration (new package,
# reinstall), not a version bump. MORPHE_PATCHES_VERSION_PIN= (empty) in the env
# takes the latest stable release. Kept here, not in config/build.env: a push
# touching build.env releases Postbox.
MORPHE_PATCHES_VERSION_PIN="${MORPHE_PATCHES_VERSION_PIN-2.7.0}"
if [ -n "${MORPHE_PATCHES_VERSION_PIN:-}" ]; then
  log "Resolving pinned morphe release $MORPHE_PATCHES_VERSION_PIN from $MORPHE_PATCHES_REPO ..."
  morphe_json="$(gh api "repos/$MORPHE_PATCHES_REPO/releases/tags/v$MORPHE_PATCHES_VERSION_PIN")"
else
  log "Resolving morphe stable release from $MORPHE_PATCHES_REPO ..."
  morphe_json="$(gh api "repos/$MORPHE_PATCHES_REPO/releases/latest")"
fi
MORPHE_VERSION="$(jq -r '.tag_name' <<<"$morphe_json" | sed 's/^v//')"
MORPHE_MPP_URL="$(jq -r '.assets[] | select(.name|endswith(".mpp")) | .browser_download_url' <<<"$morphe_json" | head -1)"
[ -n "$MORPHE_MPP_URL" ] || die "no .mpp asset on morphe release $MORPHE_VERSION"
log "  morphe = $MORPHE_VERSION"

# ---- skip logic: compare with last build release's manifest ---------------
NEEDS_BUILD="true"
LAST_ANDDEA=""; LAST_MORPHE=""; LAST_CLI=""; LAST_RESEAM=""
if [ -n "$GH_REPO" ]; then
  log "Reading last build release manifest from $GH_REPO ..."
  # Newest YouTube build release: tags "v<date>-anddea...". Vantage X ("x-v..."),
  # Claude ("claude-v...") and Postbox ("postbox-v...") publish into this same repo
  # on their own cadence with their own manifests, so anything not starting with
  # "v" must be skipped here or a newer one masks the last YouTube build and it
  # rebuilds every night (seen 2026-10-13 behind postbox-v2026.10.13).
  last_tag="$(gh api "repos/$GH_REPO/releases" --paginate 2>/dev/null \
    | jq -r --arg cache "$STOCK_CACHE_TAG" \
        '[.[] | select(.tag_name != $cache and (.tag_name|startswith("v")))]
         | first | .tag_name // empty')" || true
  if [ -n "$last_tag" ]; then
    if gh release download "$last_tag" -R "$GH_REPO" -p 'built-versions.json' \
         -O "$OUTFILE.manifest" --clobber 2>/dev/null; then
      LAST_ANDDEA="$(jq -r '.anddeaVersion // empty' "$OUTFILE.manifest")"
      LAST_MORPHE="$(jq -r '.morphePatchesVersion // empty' "$OUTFILE.manifest")"
      LAST_CLI="$(jq -r '.morpheCliVersion // empty' "$OUTFILE.manifest")"
      LAST_RESEAM="$(jq -r '.reseamCliVersion // empty' "$OUTFILE.manifest")"
      log "  last release $last_tag built with anddea=$LAST_ANDDEA morphe=$LAST_MORPHE morphe-cli=$LAST_CLI reseam=$LAST_RESEAM"
      # A manifest without reseamCliVersion is a pre-Reseam build: rebuild even
      # when the version strings happen to match.
      if [ "$LAST_ANDDEA" = "$ANDDEA_VERSION" ] && [ "$LAST_MORPHE" = "$MORPHE_VERSION" ] \
         && [ -n "$LAST_RESEAM" ]; then
        NEEDS_BUILD="false"
      fi
    else
      log "  last release has no built-versions.json - treating as build-needed"
    fi
  else
    log "  no prior build release found - first build"
  fi
else
  warn "no GITHUB_REPOSITORY/VANTAGE_REPO set - cannot read last release; forcing build"
fi

if [ "$FORCE" = "true" ]; then
  NEEDS_BUILD="true"
  log "force flag set - building regardless of skip logic"
fi

# ---- emit ----------------------------------------------------------------
{
  echo "ANDDEA_VERSION=$ANDDEA_VERSION"
  echo "ANDDEA_BUNDLE_URL=$ANDDEA_BUNDLE_URL"
  echo "MORPHE_VERSION=$MORPHE_VERSION"
  echo "MORPHE_MPP_URL=$MORPHE_MPP_URL"
  echo "MORPHE_CLI_LAST_GOOD=$LAST_CLI"
  echo "NEEDS_BUILD=$NEEDS_BUILD"
} > "$OUTFILE"
rm -f "$OUTFILE.manifest"

log "Resolved versions written to $OUTFILE"
cat "$OUTFILE"

# Also surface to GitHub Actions step outputs when available.
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "needs_build=$NEEDS_BUILD"
    echo "anddea_version=$ANDDEA_VERSION"
    echo "morphe_version=$MORPHE_VERSION"
  } >> "$GITHUB_OUTPUT"
fi

log "NEEDS_BUILD=$NEEDS_BUILD"
