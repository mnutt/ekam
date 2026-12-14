#!/bin/bash
# Run after make bin/ekam-bootstrap.
set -eu
ekam=$(realpath "$(dirname "$0")/../bin/ekam-bootstrap")
work=$(mktemp -d)
cleanup() {
  if [[ -n ${pid:-} ]]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" || true
  fi
  rm -rf "$work"
}
trap cleanup EXIT
cd "$work"
mkdir -p src vendor/nested vendor/skip
ln -s ../vendor src/lib

cat > src/probe.ekam-rule <<'RULE'
#!/bin/sh
if [ "$#" = 0 ]; then
  echo trigger filetype:.probe
  exit 0
fi
echo "findInput $1"
read input
echo "newOutput $1.result"
read output
cat "$input" > "$output"
RULE
printf '#!/bin/sh\nexit 1\n' > vendor/fail.ekam-rule
chmod +x src/probe.ekam-rule vendor/fail.ekam-rule
echo keep > vendor/nested/a.probe
echo skip > vendor/a.probe
echo skip > vendor/skip/b.probe

# Match the logical source path, and don't let * cross directory boundaries.
flags=(-x lib/fail.ekam-rule -x 'lib/*.probe' -x lib/skip)
"$ekam" "${flags[@]}"
grep -qx keep tmp/lib/nested/a.probe.result
test ! -e tmp/lib/a.probe.result
test ! -e tmp/lib/skip/b.probe.result

# Rescanning a watched directory must apply the same exclusions.
"$ekam" "${flags[@]}" -c &
pid=$!
waitForResult() {
  for i in {1..100}; do
    if grep -qx "$1" "$2" 2>/dev/null; then return; fi
    sleep 0.05
  done
  echo "Timed out waiting for $2" >&2
  exit 1
}
echo ready > src/ready.probe
waitForResult ready tmp/ready.probe.result
echo skip > vendor/new.probe
echo changed > vendor/nested/a.probe
waitForResult changed tmp/lib/nested/a.probe.result
test ! -e tmp/lib/new.probe.result
