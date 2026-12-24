#!/bin/bash
# Isolate the launcher from real apps and hardware.
set -euo pipefail
temp="$(mktemp -d)"
trap 'rm -f "$temp"/{kritadraw.sh,pgrep,open,opened,stopped,tools/waltopd}; rmdir "$temp/tools" "$temp"' EXIT
mkdir "$temp/tools"
cp kritadraw.sh "$temp/"
export PATH="$temp:$PATH"
cd "$temp"
cat > pgrep <<'EOF'
#!/bin/bash
[[ "$2" == "${BUSY:-}" ]]
EOF
cat > open <<'EOF'
#!/bin/bash
echo "$*" > ../opened
EOF
cat > tools/waltopd <<'EOF'
#!/bin/bash
if [[ "${FAIL:-}" == yes ]]; then exit 1; fi
trap 'echo yes > ../stopped; exit' TERM
echo '[ready] SEIZED' >&2
while true; do sleep 0.1; done
EOF
chmod +x pgrep open tools/waltopd
if BUSY=krita bash kritadraw.sh; then exit 1; fi
if BUSY=waltopd bash kritadraw.sh; then exit 1; fi
if FAIL=yes bash kritadraw.sh; then exit 1; fi
test ! -e opened
bash kritadraw.sh
grep -Fx -- '-W --env QT_MAC_TABLET_IGNORE_BUTTON_MAPPING=1 -a Krita' opened
test -s stopped
