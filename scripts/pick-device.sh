#!/usr/bin/env bash
# Prints "<device id> <is emulator: true|false>" for one connected device, asking when there are several.
#   scripts/pick-device.sh ios|android|any [device id or name]
set -euo pipefail
PLATFORM="${1:?usage: pick-device.sh ios|android|any [device]}"
WANT="${2:-}"

# One "id|emulator|name" line per matching device.
LIST="$(flutter devices --machine | python3 -I -c '
import json, sys
text = sys.stdin.read()
devices, _ = json.JSONDecoder().raw_decode(text[text.index("[\n"):] if "[\n" in text else "[]")
platform, want = sys.argv[1], sys.argv[2]
for d in devices:
    target = d["targetPlatform"]
    kind = "ios" if target == "ios" else "android" if target.startswith("android") else None
    if kind and platform in (kind, "any") and want in ("", d["id"], d["name"]):
        print(d["id"], str(d["emulator"]).lower(), d["name"], sep="|")
' "$PLATFORM" "$WANT")"

if [ -z "$LIST" ]; then
  echo "No matching device (platform: $PLATFORM${WANT:+, device: $WANT})." >&2
  echo "Connect a phone, or start one: flutter emulators" >&2
  exit 1
fi

COUNT="$(printf '%s\n' "$LIST" | wc -l | tr -d ' ')"
CHOICE=1
if [ "$COUNT" -gt 1 ]; then
  printf '%s\n' "$LIST" | awk -F'|' '{ printf "  %d) %s%s  [%s]\n", NR, $3, ($2 == "true" ? " (simulator)" : ""), $1 }' >&2
  if ! { true </dev/tty; } 2>/dev/null; then
    echo "Several devices and no terminal to ask in. Pass DEVICE=<id>." >&2
    exit 1
  fi
  while :; do
    printf 'Select device [1-%s]: ' "$COUNT" >&2
    read -r CHOICE </dev/tty
    [[ "$CHOICE" =~ ^[0-9]+$ ]] && [ "$CHOICE" -ge 1 ] && [ "$CHOICE" -le "$COUNT" ] && break
  done
fi

printf '%s\n' "$LIST" | sed -n "${CHOICE}p" | awk -F'|' '{ print $1, $2 }'
