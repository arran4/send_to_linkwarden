#!/usr/bin/env bash
# Verify the exact Flatpak recipe against a local Linux ZIP (including draft assets).
set -euo pipefail
archive=$(realpath "${1:?Linux ZIP path}")
manifest=${2:-}
if [[ -n "$manifest" ]]; then manifest=$(realpath "$manifest"); fi
config=$(realpath .pull-packaging.txtar)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
id=com.arran4.send_to_linkwarden_v3
python3 - "$archive" "$manifest" "$config" "$work/$id.json" <<'PY'
import datetime, hashlib, json, pathlib, sys
archive, manifest, config, output = sys.argv[1:]
archive = pathlib.Path(archive)
digest = hashlib.sha256(archive.read_bytes()).hexdigest()
if manifest:
    doc = json.loads(pathlib.Path(manifest).read_text())
else:
    import re
    template = re.split(r"(?m)^-- .+ --\r?$", pathlib.Path(config).read_text().split("-- flatpak-binary/manifest.json.tmpl --\n", 1)[1], maxsplit=1)[0]
    doc = json.loads(template.replace("{{ json .Asset.URL }}", json.dumps("https://example.invalid/local.zip")).replace("{{ json .Asset.SHA256 }}", json.dumps(digest)).replace("{{ .Version }}", "0.0.0").replace("{{ .ReleaseDate }}", datetime.date.today().isoformat()))
source = doc["modules"][-1]["sources"][0]
assert source["type"] == "archive" and source["sha256"] == digest, "Release ZIP hash mismatch"
source.pop("url")
source["path"] = str(archive)
pathlib.Path(output).write_text(json.dumps(doc, indent=2) + "\n")
PY
cd "$work"
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak-builder --user --install-deps-from=flathub --force-clean --repo=repo build "$id.json"
flatpak build-bundle repo application.flatpak "$id" master
flatpak install --user --noninteractive ./application.flatpak
flatpak info --user "$id"
flatpak run --user --command=sh "$id" -ec '
  test ! -e /app/jre
  test ! -e /app/lib/send_to_linkwarden/lib/libdartjni.so
  for binary in /app/lib/send_to_linkwarden/send_to_linkwarden /app/lib/send_to_linkwarden/lib/*.so; do
    echo "Checking $binary"
    # Plugins are loaded by the Flutter runner, whose $ORIGIN/lib search path
    # is not inherited when ldd inspects a plugin as a standalone ELF.
    result=$(LD_LIBRARY_PATH="/app/lib/send_to_linkwarden/lib:${LD_LIBRARY_PATH:-/app/lib}" ldd "$binary")
    printf "%s\n" "$result"
    if printf "%s\n" "$result" | grep -q "not found"; then exit 1; fi
  done
'
xvfb-run -a dbus-run-session -- bash -ec '
  id=com.arran4.send_to_linkwarden_v3
  # Isolated, disposable CI keyring; never unlock a real user keyring here.
  printf "%s" ci-only-password | gnome-keyring-daemon --unlock
  printf "%s" ci-only-probe | secret-tool store --label="CI probe" purpose flatpak-ci
  test "$(secret-tool lookup purpose flatpak-ci)" = ci-only-probe
  secret-tool clear purpose flatpak-ci
  flatpak run --user --nosocket=wayland --socket=x11 --env=LIBGL_ALWAYS_SOFTWARE=1 "$id" >gui.log 2>&1 &
  pid=$!
  trap "flatpak kill $id || true; cat gui.log; kill $pid 2>/dev/null || true" EXIT
  # Verify process startup; interactive authentication tests are separate.
  for i in $(seq 1 20); do
    sleep 1
    kill -0 "$pid"
  done
  ! grep -Ei "error while loading shared libraries|symbol lookup error|Failed to load dynamic library|Unhandled Exception|libdartjni.so.*not found" gui.log
'
flatpak uninstall --user --noninteractive "$id"
