#!/usr/bin/env bash
#
# patch-reseam.sh - run one Reseam patch pass for a variant, then sign the result
# with the Vantage keystore.
#
# The anddea bundle is a signed .reseam file since anddea 5.0.0, patched with the
# `reseam` CLI instead of morphe-cli. Three things differ from patch.sh:
#
# - Patch selection and option values come from a config/reseam/<variant>.json
#   selection file ({package, preset, enable, disable, options}) and are passed as
#   flags. An unknown patch name or option key makes the CLI exit non-zero before
#   it patches anything, so a renamed upstream patch fails the build by itself.
# - The CLI refuses a bundle unless its signer's public key is passed (--trust).
#   Each bundle is paired with the key it must be signed by: --bundle <file> <key>.
# - The CLI only signs with ECDSA P-256 keys, and the Vantage key is RSA 4096.
#   Installed apps only update over the same key, so the CLI signs with a
#   throwaway key it creates next to its output and apksigner then replaces that
#   signature with the Vantage one. assert.sh checks the final certificate.
#
# The CLI has no result file. A morphe-cli shaped one ({appliedPatches,
# failedPatches}, patch NAMES) is written from its log so assert.sh checks a
# Reseam variant exactly as it checks a Morphe one. appliedPatches holds every
# applied patch a user can select (hidden helper patches are left out), which
# includes selectable patches pulled in as dependencies.
#
# Usage:
#   patch-reseam.sh --reseam <cli> --bundle <bundle.reseam> <signer public key> \
#            --config <selection.json> --keystore <ks> --apk <stock.apk> \
#            --out <out.apk> --result <result.json> --log <patch.log> --tmp <dir>
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
load_build_env
command -v jq >/dev/null 2>&1 || die "jq not found"

RESEAM="" CONFIG="" KEYSTORE="" APK="" OUT="" RESULT="" LOG="" TMP=""
BUNDLES=() KEYS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --reseam) RESEAM="$2"; shift 2;;
    --bundle) BUNDLES+=("$2"); KEYS+=("${3:?--bundle needs <file> <signer public key>}"); shift 3;;
    --config) CONFIG="$2"; shift 2;;
    --keystore) KEYSTORE="$2"; shift 2;;
    --apk) APK="$2"; shift 2;;
    --out) OUT="$2"; shift 2;;
    --result) RESULT="$2"; shift 2;;
    --log) LOG="$2"; shift 2;;
    --tmp) TMP="$2"; shift 2;;
    *) die "unknown arg: $1";;
  esac
done
for v in RESEAM CONFIG KEYSTORE APK OUT RESULT LOG TMP; do
  [ -n "${!v}" ] || die "patch-reseam.sh: missing --$(tr '[:upper:]' '[:lower:]' <<<"$v")"
  case "$v" in CONFIG|KEYSTORE|APK) [ -f "${!v}" ] || die "not found: ${!v}";; esac
done
[ -x "$RESEAM" ] || die "reseam CLI not found or not executable: $RESEAM"
export RESEAM_BIN="$RESEAM"   # reseam_cli (lib.sh) runs it with an empty environment
[ "${#BUNDLES[@]}" -gt 0 ] || die "patch-reseam.sh: missing --bundle"
for b in "${BUNDLES[@]}"; do [ -f "$b" ] || die "not found: $b"; done

mkdir -p "$(dirname "$OUT")" "$(dirname "$RESULT")" "$(dirname "$LOG")" "$TMP"

# ---- flags from the selection file ---------------------------------------
PRESET="$(jq -r '.preset' "$CONFIG")"
case "$PRESET" in recommended|all|none) ;; *) die "$(basename "$CONFIG"): preset must be recommended, all or none";; esac
ARGS=(--preset "$PRESET")
names=""
for i in "${!BUNDLES[@]}"; do
  ARGS+=(--bundle "${BUNDLES[$i]}" --trust "${KEYS[$i]}"); names="$names $(basename "${BUNDLES[$i]}")"
done
while IFS= read -r n; do ARGS+=(--enable "$n"); done < <(jq -r '.enable[]?' "$CONFIG")
while IFS= read -r n; do ARGS+=(--disable "$n"); done < <(jq -r '.disable[]?' "$CONFIG")
# One --option per value. Icon options name a repo-relative folder
# ("config/icon/vantage"); the CLI resolves paths against its own working
# directory, so those are made absolute here.
while IFS= read -r o; do
  ARGS+=(--option "${o/=config\/icon\//=$VANTAGE_ROOT/config/icon/}")
done < <(jq -r '.options // {} | to_entries[] | .key as $p | .value | to_entries[]
                | "\($p).\(.key)=\(.value)"' "$CONFIG")

log "Patching $(basename "$APK") -> $(basename "$OUT")"
log "  bundles=${names# } selection=$(basename "$CONFIG") preset=$PRESET"

# ---- patch ---------------------------------------------------------------
# The CLI signs with <name>.pk8/.der next to its output, creating them when
# missing. Both live in the per-variant temp dir and are deleted below.
UNSIGNED="$TMP/reseam-out.apk"
rm -f "$UNSIGNED" "$TMP/reseam-out.pk8" "$TMP/reseam-out.der" "$OUT"
set +e
reseam_cli patch "$APK" "${ARGS[@]}" --output "$UNSIGNED" > "$LOG.raw" 2>&1
rc=$?
set -e
# The CLI colors its log even when it is not a terminal; assert.sh greps plain text.
sed -E $'s/\x1b\\[[0-9;]*m//g' "$LOG.raw" > "$LOG"; rm -f "$LOG.raw"
grep -vE ' patch (started|applied) ' "$LOG" || true
[ "$rc" -eq 0 ] || die "reseam exited $rc (see $LOG). A non-zero exit is a genuine failure (unknown patch or option, untrusted bundle, or a patch that did not apply) - do not add --leave-out-failed."
[ -f "$UNSIGNED" ] || die "reseam reported success but produced no output APK"

# ---- result JSON (names, as morphe-cli writes it) ------------------------
LIST="$TMP/bundle-list.json"
LIST_ARGS=()
for i in "${!BUNDLES[@]}"; do LIST_ARGS+=(--trust "${KEYS[$i]}" "${BUNDLES[$i]}"); done
reseam_cli bundle list --json "${LIST_ARGS[@]}" > "$LIST" || die "reseam bundle list failed"
sed -nE 's/.* patch applied patch=([^ ]+)$/\1/p' "$LOG" | sort -u > "$TMP/applied-ids.txt"
sed -nE 's/.* patch failed patch=([^ ]+).*/\1/p' "$LOG" | sort -u > "$TMP/failed-ids.txt"
[ -s "$TMP/applied-ids.txt" ] || die "no 'patch applied' lines in $LOG - the CLI's log format changed, update patch-reseam.sh"
jq -n --rawfile applied "$TMP/applied-ids.txt" --rawfile failed "$TMP/failed-ids.txt" \
      --slurpfile list "$LIST" '
  ($list[0].patches | map({key: "\(.bundle)/\(.id)", value: .}) | from_entries) as $byRef
  | def names($ids): $ids | split("\n") | map(select(length > 0)) | map($byRef[.])
      | map(select(. != null and (.hidden | not)) | .name) | unique;
  {appliedPatches: names($applied), failedPatches: names($failed)}' > "$RESULT"
log "  applied $(wc -l < "$TMP/applied-ids.txt" | tr -d ' ') patches, $(jq '.appliedPatches | length' "$RESULT") of them selectable"

# ---- sign with the Vantage key -------------------------------------------
: "${VANTAGE_KEYSTORE_PASS:?VANTAGE_KEYSTORE_PASS must be set (keystore + entry password)}"
KS_ALIAS="${VANTAGE_KEYSTORE_ALIAS:-vantage}"
APKSIGNER="$(find_sdk_tool apksigner || true)"
[ -n "$APKSIGNER" ] || die "apksigner not found (Android SDK build-tools needed to sign Reseam output with the Vantage key)"
# v2 only, like every morphe-cli signed Vantage APK before it (all variants are minSdk 26+).
"$APKSIGNER" sign --ks "$KEYSTORE" --ks-key-alias "$KS_ALIAS" \
  --ks-pass env:VANTAGE_KEYSTORE_PASS --key-pass env:VANTAGE_KEYSTORE_PASS \
  --v1-signing-enabled false --v2-signing-enabled true --v3-signing-enabled false \
  --out "$OUT" "$UNSIGNED" || die "apksigner could not sign $(basename "$OUT") with the Vantage keystore"
rm -f "$UNSIGNED" "$TMP/reseam-out.pk8" "$TMP/reseam-out.der" "$OUT.idsig"
"$APKSIGNER" verify "$OUT" >/dev/null || die "apksigner verify failed on $OUT"
# apksigner does not check alignment; Android 11+ refuses an APK whose
# resources.arsc is compressed or not 4-byte aligned.
ZIPALIGN="$(find_sdk_tool zipalign || true)"
if [ -n "$ZIPALIGN" ]; then
  "$ZIPALIGN" -c 4 "$OUT" >/dev/null || die "zipalign check failed on $OUT (the Reseam output is not 4-byte aligned)"
else
  warn "zipalign not found - skipping the alignment check"
fi
log "Patch OK: $OUT ($(du -h "$OUT" | cut -f1))"
