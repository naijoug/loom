#!/bin/bash
# Public release settings only. Private keys and notary credentials stay in the Keychain.
if [ -f "${HOME}/.config/naijoug/apple-release.env" ]; then
  # shellcheck disable=SC1091
  source "${HOME}/.config/naijoug/apple-release.env"
fi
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
export NOTARY_PROFILE="${NOTARY_PROFILE:-<NOTARY_PROFILE>}"
export SPARKLE_KEY_ACCOUNT="${SPARKLE_KEY_ACCOUNT:-com.naijoug.loom.native}"
export LOOM_RELEASE_REPOSITORY="${LOOM_RELEASE_REPOSITORY:-naijoug/loom}"
