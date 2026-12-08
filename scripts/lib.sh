#!/usr/bin/env bash
# Shared helpers for Vantage build scripts. Source this, do not execute it.
# Every script that sources this runs under `set -euo pipefail`.

# Repo root = parent of scripts/. Resolve regardless of caller CWD.
VANTAGE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export VANTAGE_ROOT

# ---- logging -------------------------------------------------------------
log()  { printf '%s [vantage] %s\n' "$(date -u +%H:%M:%S)" "$*"; }
warn() { printf '%s [vantage][WARN] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
die()  { printf '%s [vantage][FAIL] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; exit 1; }

# Re-run a command a few times before giving up. GitHub's release/asset API
# throws the odd 5xx, so wrap the flaky network calls in this.
retry() {
  local tries="$1"; shift
  local n=1
  until "$@"; do
    if [ "$n" -ge "$tries" ]; then return 1; fi
    warn "attempt $n/$tries failed, retrying in $((n*5))s: $*"
    sleep "$((n*5))"
    n=$((n+1))
  done
}

# ---- config --------------------------------------------------------------
load_build_env() {
  local env_file="$VANTAGE_ROOT/config/build.env"
  [ -f "$env_file" ] || die "missing config/build.env"
  # shellcheck disable=SC1090
  set -a; . "$env_file"; set +a
}

# ---- signing keystore ----------------------------------------------------
# Materialize the signing keystore to $1 from the VANTAGE_KEYSTORE_B64 secret
# (CI) or a local VANTAGE_KEYSTORE_FILE, then export the pass + alias. base64
# round-trips byte-for-byte, so the decoded file still matches the pinned
# VANTAGE_KEYSTORE_SHA256 guard. Shared by build.sh and build-x.sh so the two
# never drift. The key is never committed - the repo is public.
resolve_signing_keystore() {
  local dest="${1:?keystore dest path}"
  if [ -n "${VANTAGE_KEYSTORE_B64:-}" ]; then
    printf '%s' "$VANTAGE_KEYSTORE_B64" | base64 -d > "$dest" \
      || die "failed to base64-decode VANTAGE_KEYSTORE_B64"
    log "decoded signing keystore from VANTAGE_KEYSTORE_B64"
  elif [ -n "${VANTAGE_KEYSTORE_FILE:-}" ] && [ -f "${VANTAGE_KEYSTORE_FILE}" ]; then
    cp "$VANTAGE_KEYSTORE_FILE" "$dest"
    log "using local signing keystore from VANTAGE_KEYSTORE_FILE"
  else
    die "no signing keystore: set VANTAGE_KEYSTORE_B64 (CI secret) or VANTAGE_KEYSTORE_FILE (local path)"
  fi
  : "${VANTAGE_KEYSTORE_PASS:?VANTAGE_KEYSTORE_PASS must be set (keystore + entry password)}"
  export VANTAGE_KEYSTORE_PASS VANTAGE_KEYSTORE_ALIAS="${VANTAGE_KEYSTORE_ALIAS:-vantage}"
}

# ---- Android SDK tools ---------------------------------------------------
# ubuntu-latest ships the Android SDK (aapt/aapt2/apksigner). Prefer PATH, then
# $ANDROID_HOME / $ANDROID_SDK_ROOT build-tools (highest version wins).
find_sdk_tool() {
  local tool="$1" found
  if command -v "$tool" >/dev/null 2>&1; then command -v "$tool"; return 0; fi
  local root
  for root in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}"; do
    [ -n "$root" ] && [ -d "$root/build-tools" ] || continue
    found="$(find "$root/build-tools" -maxdepth 2 -name "$tool" -type f 2>/dev/null | sort -V | tail -1)"
    [ -n "$found" ] && { printf '%s\n' "$found"; return 0; }
  done
  return 1
}

# sha256 of a file, hex only, portable across coreutils / macOS.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# ---- Google Play (apkeep) -----------------------------------------------------
# Play only ever serves the current release of an app, so a Play download is
# both the version answer and the file. gplay_bundle downloads the splits once
# per build dir and repacks them as a zip that verify_bundle() reads (base as
# "<pkg>.apk", splits as "config.<x>.apk"); later calls reuse it. Prints the zip
# path on stdout, logs on stderr.
gplay_bundle() {
  local pkg="$1" dir="$VANTAGE_ROOT/build/gplay" bin
  local zipf="$dir/$pkg.zip"
  if [ -s "$zipf" ]; then printf '%s\n' "$zipf"; return 0; fi
  if [ -z "${GOOGLE_PLAY_EMAIL:-}" ] || [ -z "${GOOGLE_PLAY_AAS_TOKEN:-}" ]; then
    warn "  googleplay: GOOGLE_PLAY_EMAIL / GOOGLE_PLAY_AAS_TOKEN not set - skipping"; return 1
  fi
  bin="$(apkeep_bin "$dir")" || return 1
  local tmp; tmp="$(mktemp -d)"
  log "  googleplay: apkeep $pkg (current Play release)" >&2
  if ! "$bin" -a "$pkg" -d google-play -e "$GOOGLE_PLAY_EMAIL" -t "$GOOGLE_PLAY_AAS_TOKEN" \
       --accept-tos -o split_apk=true,device=px_9a "$tmp" >&2; then
    warn "  googleplay: apkeep failed"; rm -rf "$tmp"; return 1
  fi
  local src="$tmp/$pkg" f name
  if [ ! -f "$src/$pkg.apk" ]; then
    warn "  googleplay: apkeep wrote no $pkg/$pkg.apk (got: $(cd "$tmp" && find . -type f | tr '\n' ' '))"; rm -rf "$tmp"; return 1
  fi
  for f in "$src"/"$pkg".*.apk; do
    [ -e "$f" ] || continue
    name="$(basename "$f")"; mv "$f" "$src/${name#"$pkg".}"
  done
  mkdir -p "$dir"
  (cd "$src" && zip -q -X "$zipf.part" ./*.apk) || { warn "  googleplay: zip failed"; rm -rf "$tmp"; return 1; }
  mv "$zipf.part" "$zipf"; rm -rf "$tmp"
  printf '%s\n' "$zipf"
}

# versionName of the base APK inside a gplay_bundle zip.
gplay_version() {
  local pkg="$1" zipf aapt tmp ver
  zipf="$(gplay_bundle "$pkg")" || return 1
  aapt="$(find_sdk_tool aapt)" || { warn "  googleplay: aapt not found"; return 1; }
  tmp="$(mktemp -d)"
  unzip -qo "$zipf" "$pkg.apk" -d "$tmp" || { rm -rf "$tmp"; return 1; }
  ver="$("$aapt" dump badging "$tmp/$pkg.apk" 2>/dev/null | grep -oE "versionName='[^']*'" | head -1 | sed -E "s/versionName='([^']*)'/\1/")"
  rm -rf "$tmp"
  [ -n "$ver" ] && printf '%s\n' "$ver"
}

# Path to an apkeep binary: one on PATH, else the pinned Linux release.
apkeep_bin() {
  local dir="$1" bin
  if command -v apkeep >/dev/null 2>&1; then command -v apkeep; return 0; fi
  : "${APKEEP_VERSION:?}"; : "${APKEEP_URL:?}"; : "${APKEEP_SHA256:?}"
  bin="$dir/apkeep-$APKEEP_VERSION"
  mkdir -p "$dir"
  if [ ! -x "$bin" ]; then
    curl -fsSL "$APKEEP_URL" -o "$bin.part" || { warn "  googleplay: apkeep download failed"; return 1; }
    if [ "$(sha256_of "$bin.part")" != "$APKEEP_SHA256" ]; then
      warn "  googleplay: apkeep sha256 mismatch - refusing it"; rm -f "$bin.part"; return 1
    fi
    chmod +x "$bin.part"; mv "$bin.part" "$bin"
  fi
  printf '%s\n' "$bin"
}

# ---- morphe-cli ------------------------------------------------------------
# Pick the morphe-cli jar and set MORPHE_CLI_VERSION + CLI_JAR. The patch format
# is coupled to the cli: a bundle that needs a newer patcher API dies with a
# NoClassDefFoundError (morphe-patches 1.36.0, 1.40.0 and 1.44.0 each broke the
# nightly for days while the cli sat on a hand-bumped pin). So the cli floats:
#   - MORPHE_CLI_VERSION set (env or build.env) -> that exact version, no fallback
#   - otherwise the latest stable release of MORPHE_CLI_REPO, and if it cannot
#     load every bundle, the version the last successful release was built with
# A candidate is accepted only when `list-versions` loads each bundle cleanly.
# Usage: setup_morphe_cli <tools_dir> <last_good_version|""> <mpp>...
setup_morphe_cli() {
  local tools="$1" last_good="$2"; shift 2
  local -a cands=()
  if [ -n "${MORPHE_CLI_VERSION:-}" ]; then
    cands=("$MORPHE_CLI_VERSION")
    log "morphe-cli pinned to $MORPHE_CLI_VERSION (MORPHE_CLI_VERSION)"
  else
    local latest
    latest="$(retry 3 gh api "repos/$MORPHE_CLI_REPO/releases/latest" --jq '.tag_name')" \
      || die "could not read the latest morphe-cli release from $MORPHE_CLI_REPO"
    latest="${latest#v}"
    cands=("$latest")
    [ -n "$last_good" ] && [ "$last_good" != "$latest" ] && cands+=("$last_good")
    log "morphe-cli candidates: ${cands[*]} (latest stable, then last good)"
  fi

  local v jar url json
  for v in "${cands[@]}"; do
    jar="$tools/morphe-cli-$v-all.jar"
    if [ ! -f "$jar" ]; then
      json="$(gh api "repos/$MORPHE_CLI_REPO/releases/tags/v$v" 2>/dev/null \
        || gh api "repos/$MORPHE_CLI_REPO/releases/tags/$v" 2>/dev/null)" || json=""
      url="$(jq -r '.assets[]? | select(.name|endswith("-all.jar")) | .browser_download_url' <<<"${json:-null}" | head -1)"
      if [ -z "$url" ]; then warn "morphe-cli $v: no -all.jar asset, skipping"; continue; fi
      log "download morphe-cli-$v-all.jar"
      retry 3 curl -fsSL "$url" -o "$jar" || { rm -f "$jar"; warn "morphe-cli $v: download failed, skipping"; continue; }
    fi
    if cli_loads_bundles "$jar" "$@"; then
      MORPHE_CLI_VERSION="$v"; CLI_JAR="$jar"
      log "morphe-cli = $v"
      return 0
    fi
    warn "morphe-cli $v cannot load the patch bundles, trying the next candidate"
  done
  die "no morphe-cli candidate (${cands[*]}) could load: $*"
}

# True when `list-versions` loads every bundle with no JVM linkage error. Prints
# the output of the first failure so the log shows which class was missing.
cli_loads_bundles() {
  local jar="$1" mpp out rc; shift
  for mpp in "$@"; do
    rc=0
    out="$(java -jar "$jar" list-versions --patches="$mpp" 2>&1)" || rc=$?
    if [ "$rc" -ne 0 ] || grep -qE 'NoClassDefFoundError|ClassNotFoundException|NoSuchMethodError|NoSuchFieldError|AbstractMethodError|IncompatibleClassChangeError' <<<"$out"; then
      warn "$(basename "$jar") failed to load $(basename "$mpp") (java exit $rc)"
      grep -E 'Exception|Error' <<<"$out" | head -5 | sed 's/^/  /' >&2 || true
      return 1
    fi
  done
}

# Resolve the newest patch-compatible app version for a package from a .mpp
# bundle via `morphe-cli list-versions` (newest version in the top patch-count
# tier). A non-empty $4 pins/overrides. Single source of truth for the most
# compatible version to build.
# Usage: resolve_target_version <cli_jar> <mpp> <package> [pin]
resolve_target_version() {
  local jar="$1" mpp="$2" pkg="$3" pin="${4:-}"
  if [ -n "$pin" ]; then printf '%s\n' "$pin"; return 0; fi
  # Keep stderr and surface it on failure: the 07-23/24 CI failures (runs
  # 30001758724/30087966622) looked like empty output but were really a
  # NoClassDefFoundError (morphe-patches 1.36.0 needs a newer cli than the old
  # 1.9.1 pin) that 2>/dev/null had discarded. The retry only helps genuinely
  # transient JVM/runner flakes; a persistent crash fails fast three times and
  # dies with the stack trace in the log.
  local out rc attempt errf
  errf="$(mktemp)"
  for attempt in 1 2 3; do
    rc=0
    out="$(java -jar "$jar" list-versions --patches="$mpp" -f "$pkg" 2>"$errf" \
      | sed 's/\x1b\[[0-9;]*m//g')" || rc=$?
    if [ "$rc" -eq 0 ] && grep -qE '\([0-9]+ patches\)' <<<"$out"; then break; fi
    warn "list-versions attempt $attempt/3 for $pkg failed (java exit $rc)"
    [ -s "$errf" ] && sed 's/^/  [stderr] /' "$errf" >&2
    [ -n "$out" ] && sed 's/^/  [stdout] /' <<<"$out" >&2
    [ "$attempt" -lt 3 ] && sleep $((attempt * 5))
  done
  rm -f "$errf"
  # Lines like "\t20.51.39 (60 patches)" or "\t12.2.0-release.0 (67 patches)". Take
  # the max patch-count tier, then the newest version in it. Keep the FULL version
  # token (everything before " (") instead of a digits-only regex, so a suffixed
  # string like "12.2.0-release.0" survives for the versionName gate - stripping it
  # to "12.2.0" would never match the real APK. Drop "-ripped" targets: those are
  # repackaged, non-vendor-signed builds that can't pass the signing-cert gate.
  # Instagram lines carry a per-ABI versionCode block between the version and the
  # count ("447.0.0.55.81 [versionCodes: ARM64_V8A=385311895] (52 patches)"); the
  # last sed expression drops it. Lines without that block (X, YouTube, Music) do
  # not match it, so their result is unchanged.
  local maxc; maxc="$(grep -oE '\(([0-9]+) patches\)' <<<"$out" | grep -oE '[0-9]+' | sort -n | tail -1)"
  [ -n "$maxc" ] || die "list-versions produced no versions for $pkg"
  grep -E "\($maxc patches\)" <<<"$out" \
    | sed -E 's/^[[:space:]]+//; s/[[:space:]]*\([0-9]+ patches\).*$//; s/[[:space:]]*\[versionCodes:[^]]*\]//' \
    | grep -viE 'ripped' | sort -V | tail -1
}

# True when <ver> is one of the versions the bundle lists for <pkg>, whatever its
# patch count (`morphe-cli list-versions`, same line format as above). For a build
# that turns off morphe-cli's own version check: resolve_target_version hands a
# pin back unchecked, so this is what keeps a typo'd or stale pin from being
# patched as if it were supported.
# Usage: bundle_lists_version <cli_jar> <mpp> <package> <version>
bundle_lists_version() {
  local jar="$1" mpp="$2" pkg="$3" ver="$4" out
  out="$(java -jar "$jar" list-versions --patches="$mpp" -f "$pkg" 2>/dev/null \
    | sed 's/\x1b\[[0-9;]*m//g')" || return 1
  grep -E '\([0-9]+ patches\)' <<<"$out" \
    | sed -E 's/^[[:space:]]+//; s/[[:space:]]*\([0-9]+ patches\).*$//; s/[[:space:]]*\[versionCodes:[^]]*\]//' \
    | grep -Fxq -- "$ver"
}

# ---- Reseam CLI (anddea 5.0.0+ bundles) -----------------------------------
# The engine version a .reseam bundle was built for, from its manifest.
reseam_bundle_engine() { # <bundle.reseam>
  unzip -p "$1" manifest.toml 2>/dev/null | sed -nE 's/^engine = "([^"]+)".*/\1/p' | head -1
}

# Sets RESEAM_BIN, RESEAM_CLI_VERSION and RESEAM_CLI_SHA256.
#
# The CLI is published per engine version and a bundle names the engine it was
# built for, so the version follows the bundle (RESEAM_CLI_VERSION pins it). A
# version listed in config/reseam-cli-sha256.txt must match the hash recorded
# there. A version that is not listed stops the build: the publisher posts no
# checksums, the binary runs on the machine that holds the signing keystore, and
# the bundle (a third party) picks the version, so a new one waits until somebody
# has looked at it and recorded its hash. RESEAM_ALLOW_UNPINNED=1 runs an
# unlisted version once, on purpose (a trial of a new engine). The CLI ships for
# linux-x64 and Windows only: anywhere else set RESEAM_BIN to something that runs
# it (a container wrapper) and RESEAM_SCRUB_ENV=0 if that wrapper needs its env.
#
# Usage: setup_reseam_cli <tools_dir> <bundle.reseam>
setup_reseam_cli() {
  local tools="$1" bundle="$2" engine
  engine="$(reseam_bundle_engine "$bundle")"
  [ -n "$engine" ] || die "could not read the engine version from $(basename "$bundle")"
  if [ -n "${RESEAM_BIN:-}" ]; then
    [ -x "$RESEAM_BIN" ] || die "RESEAM_BIN is not executable: $RESEAM_BIN"
    RESEAM_CLI_VERSION="${RESEAM_CLI_VERSION:-$engine}"; RESEAM_CLI_SHA256="local"
    log "reseam CLI = $RESEAM_BIN (RESEAM_BIN override, bundle engine $engine)"
    export RESEAM_BIN RESEAM_CLI_VERSION RESEAM_CLI_SHA256
    return 0
  fi
  [ "$(uname -s)-$(uname -m)" = "Linux-x86_64" ] \
    || die "the Reseam CLI ships for linux-x64 only; set RESEAM_BIN to a wrapper that runs it here"
  RESEAM_CLI_VERSION="${RESEAM_CLI_VERSION:-$engine}"
  : "${RESEAM_CLI_URL:?RESEAM_CLI_URL must be set in config/build.env}"
  RESEAM_BIN="$tools/reseam-$RESEAM_CLI_VERSION"
  if [ ! -f "$RESEAM_BIN" ]; then
    log "download reseam CLI $RESEAM_CLI_VERSION"
    retry 3 curl -fsSL "${RESEAM_CLI_URL//\{version\}/$RESEAM_CLI_VERSION}" -o "$RESEAM_BIN" \
      || { rm -f "$RESEAM_BIN"; die "could not download the Reseam CLI $RESEAM_CLI_VERSION"; }
  fi
  chmod +x "$RESEAM_BIN"
  RESEAM_CLI_SHA256="$(sha256_of "$RESEAM_BIN")"
  local want
  want="$(awk -v v="$RESEAM_CLI_VERSION" '$1 == v { print $2 }' "$VANTAGE_ROOT/config/reseam-cli-sha256.txt" | head -1)"
  if [ -n "$want" ]; then
    [ "$want" = "$RESEAM_CLI_SHA256" ] \
      || { rm -f "$RESEAM_BIN"; die "Reseam CLI $RESEAM_CLI_VERSION sha256 mismatch: expected $want got $RESEAM_CLI_SHA256"; }
    log "reseam CLI = $RESEAM_CLI_VERSION (sha256 pinned)"
  elif [ "${RESEAM_ALLOW_UNPINNED:-}" = "1" ]; then
    warn "reseam CLI $RESEAM_CLI_VERSION is not in config/reseam-cli-sha256.txt (sha256 $RESEAM_CLI_SHA256) - running it because RESEAM_ALLOW_UNPINNED=1"
  else
    rm -f "$RESEAM_BIN"
    die "reseam CLI $RESEAM_CLI_VERSION has no recorded hash and was not run. The bundle asks for a new engine version: check the release, then add this line to config/reseam-cli-sha256.txt: $RESEAM_CLI_VERSION $RESEAM_CLI_SHA256"
  fi
  export RESEAM_BIN RESEAM_CLI_VERSION RESEAM_CLI_SHA256
}

# Sets BCPROV_JAR: the pinned BouncyCastle provider jar apksigner needs to read
# the BKS signing keystore. Usage: setup_bcprov <tools_dir>
setup_bcprov() {
  local tools="$1"
  : "${BCPROV_VERSION:?}"; : "${BCPROV_URL:?}"; : "${BCPROV_SHA256:?}"
  BCPROV_JAR="$tools/bcprov-$BCPROV_VERSION.jar"
  if [ ! -f "$BCPROV_JAR" ]; then
    log "download bcprov-$BCPROV_VERSION.jar"
    retry 3 curl -fsSL "$BCPROV_URL" -o "$BCPROV_JAR" || { rm -f "$BCPROV_JAR"; die "could not download bcprov $BCPROV_VERSION"; }
  fi
  local got; got="$(sha256_of "$BCPROV_JAR")"
  [ "$got" = "$BCPROV_SHA256" ] \
    || { rm -f "$BCPROV_JAR"; die "bcprov $BCPROV_VERSION sha256 mismatch: expected $BCPROV_SHA256 got $got"; }
  export BCPROV_JAR
}

# Sign an APK with the Vantage keystore through apksigner, v2 only (what
# morphe-cli produced for every Vantage APK before; all variants are minSdk 26+).
# The keystore type is read from the file: morphe-cli keystores are BouncyCastle
# BKS, which needs BCPROV_JAR (setup_bcprov); PKCS#12 and JKS load natively.
# Usage: apksign_vantage <keystore> <in.apk> <out.apk>
apksign_vantage() {
  local ks="$1" in="$2" out="$3" apksigner jar magic
  : "${VANTAGE_KEYSTORE_PASS:?VANTAGE_KEYSTORE_PASS must be set (keystore + entry password)}"
  apksigner="$(find_sdk_tool apksigner || true)"
  [ -n "$apksigner" ] || die "apksigner not found (Android SDK build-tools needed to sign with the Vantage key)"
  # apksigner takes the input APK last: every option goes before it.
  local -a args=(--ks "$ks" --ks-key-alias "${VANTAGE_KEYSTORE_ALIAS:-vantage}"
    --ks-pass env:VANTAGE_KEYSTORE_PASS --key-pass env:VANTAGE_KEYSTORE_PASS
    --v1-signing-enabled false --v2-signing-enabled true --v3-signing-enabled false
    --out "$out")
  magic="$(head -c 4 "$ks" | od -An -tx1 | tr -d ' \n')"
  case "$magic" in
    30*|feedfeed)   # PKCS#12 (a DER SEQUENCE) or JKS
      "$apksigner" sign "${args[@]}" "$in" || return 1
      ;;
    *)              # BKS
      [ -n "${BCPROV_JAR:-}" ] && [ -f "$BCPROV_JAR" ] || die "the keystore is BKS: BCPROV_JAR must point at the BouncyCastle provider jar (setup_bcprov)"
      jar="$(dirname "$apksigner")/lib/apksigner.jar"
      [ -f "$jar" ] || die "apksigner.jar not found next to $apksigner"
      java -cp "$jar:$BCPROV_JAR" com.android.apksigner.ApkSignerTool sign "${args[@]}" \
        --ks-type BKS --ks-provider-class org.bouncycastle.jce.provider.BouncyCastleProvider "$in" || return 1
      ;;
  esac
  rm -f "$out.idsig"
  "$apksigner" verify "$out" >/dev/null || return 1
}

# Run the Reseam CLI. It is a third-party binary with no use for the keystore
# password or the GitHub token, so it gets an empty environment.
reseam_cli() {
  : "${RESEAM_BIN:?RESEAM_BIN not set (run setup_reseam_cli first)}"
  if [ "${RESEAM_SCRUB_ENV:-1}" = "1" ]; then
    env -i PATH="$PATH" HOME="${TMPDIR:-/tmp}" NO_COLOR=1 "$RESEAM_BIN" "$@"
  else
    NO_COLOR=1 "$RESEAM_BIN" "$@"
  fi
}

# `reseam bundle list --json` for one bundle, refusing a bundle that is not
# signed by the expected key. Usage: reseam_bundle_list <bundle> <pubkey> <out.json>
reseam_bundle_list() {
  local bundle="$1" key="$2" out="$3"
  reseam_cli bundle list --json --trust "$key" "$bundle" > "$out" \
    || die "reseam bundle list failed for $(basename "$bundle")"
  jq -e --arg k "$key" '.bundles | length == 1 and .[0].public_key == $k and .[0].trusted == true
                        and ((.[0].problem // "") == "")' "$out" >/dev/null \
    || die "$(basename "$bundle") is not a clean bundle signed by $key: $(jq -c '.bundles' "$out")"
}

# Newest patch-compatible app version for a package from a `reseam bundle list
# --json` listing: the newest version in the top patch-count tier, as
# resolve_target_version does for a .mpp. A non-empty $3 pins/overrides.
resolve_target_version_reseam() {
  local list="$1" pkg="$2" pin="${3:-}"
  if [ -n "$pin" ]; then printf '%s\n' "$pin"; return 0; fi
  local tiers
  tiers="$(jq -r --arg p "$pkg" '
    [.patches[] | select(.hidden | not) | .compatibility.packages[]?
     | select(.package == $p) | .versions[]?]
    | group_by(.) | map({v: .[0], n: length}) | (map(.n) | max) as $max
    | map(select(.n == $max))[] | .v' "$list")"
  [ -n "$tiers" ] || die "the bundle lists no versions for $pkg"
  sort -V <<<"$tiers" | tail -1
}

# Read a data file into a bash array, skipping blank lines and # comments.
# Usage: read_list OUT_ARRAY_NAME path/to/file
read_list() {
  local __arr="$1" __file="$2" __line
  eval "$__arr=()"
  [ -f "$__file" ] || die "missing list file: $__file"
  while IFS= read -r __line || [ -n "$__line" ]; do
    __line="${__line%%$'\r'}"                 # tolerate stray CR
    case "$__line" in ''|\#*) continue;; esac
    eval "$__arr+=(\"\$__line\")"
  done < "$__file"
}
