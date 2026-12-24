#!/bin/bash
# Keep the pen process and the Qt setting scoped to this Krita session.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR/tools"

if pgrep -ix krita >/dev/null; then
    echo "Krita is already open. Save your drawings and quit it before using this launcher." >&2
    exit 1
fi
if pgrep -x waltopd >/dev/null; then
    echo "waltopd is already running. Stop it first or launch Krita with open --env QT_MAC_TABLET_IGNORE_BUTTON_MAPPING=1 -a Krita." >&2
    exit 1
fi

if [[ ! -x ./waltopd || waltopd.swift -nt ./waltopd ]]; then
    echo "Building waltopd..."
    swiftc -O -o waltopd waltopd.swift
fi

# Check this invocation's stderr so a stale log cannot signal readiness.
startup="$(mktemp "${TMPDIR:-/tmp}/waltop-start.XXXXXX")"
./waltopd 2>"$startup" &
pen_pid=$!
cleanup() {
    kill -TERM "$pen_pid" 2>/dev/null || true
    wait "$pen_pid" 2>/dev/null || true
    rm -f -- "$startup"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

for ((i=0; i<100; i++)); do
    if ! kill -0 "$pen_pid" 2>/dev/null; then
        cat "$startup" >&2
        exit 1
    fi
    if grep -Fq '[ready] SEIZED' "$startup"; then
        echo "Pen ready. Leave this terminal open. Quit Krita to stop this session."
        open -W --env QT_MAC_TABLET_IGNORE_BUTTON_MAPPING=1 -a Krita
        exit 0
    fi
    sleep 0.1
done
echo "Timed out waiting for the tablet. Check tools/waltopd.log and macOS permissions." >&2
cat "$startup" >&2
exit 1
