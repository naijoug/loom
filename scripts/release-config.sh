#!/bin/bash
# Public release settings only. Private signing identities and Keychain profile names live outside this repo.
_loom_config_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
for _loom_env in \
  "${APPLE_RELEASE_CONFIG:-}" \
  "${HOME}/.config/naijoug/apple-release.env" \
  "${_loom_config_dir}/release-config.local.sh"
do
  if [ -n "$_loom_env" ] && [ -f "$_loom_env" ]; then
    # shellcheck disable=SC1090
    source "$_loom_env"
    break
  fi
done
unset _loom_config_dir _loom_env
if [ -z "${DEVELOPER_ID_APPLICATION:-}" ] && command -v security >/dev/null 2>&1; then
  _loom_ids="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | awk '!seen[$0]++')"
  if [ "$(printf '%s\n' "$_loom_ids" | sed '/^$/d' | wc -l | tr -d ' ')" = "1" ]; then
    DEVELOPER_ID_APPLICATION="$_loom_ids"
  fi
  unset _loom_ids
fi
if [ -z "${DEVELOPMENT_TEAM:-}" ] && [[ "${DEVELOPER_ID_APPLICATION:-}" =~ \(([A-Z0-9]{10})\)$ ]]; then
  DEVELOPMENT_TEAM="${BASH_REMATCH[1]}"
fi
export DEVELOPER_ID_APPLICATION="${DEVELOPER_ID_APPLICATION:-}"
export DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
export NOTARY_PROFILE="${NOTARY_PROFILE:-}"
export SPARKLE_KEY_ACCOUNT="${SPARKLE_KEY_ACCOUNT:-com.naijoug.loom.native}"
export LOOM_RELEASE_REPOSITORY="${LOOM_RELEASE_REPOSITORY:-naijoug/loom}"
