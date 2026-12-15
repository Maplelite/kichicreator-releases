#!/usr/bin/env bash
# REL2 bootstrap (owner, 14 December: GitHub Actions is locked, so no signed release can be made
# until Build release runs on the VPS). Run ONCE, as root, on the VPS made by tools/vps/install.sh:
#
#   curl -fsSL https://raw.githubusercontent.com/maplelite/kichicreator-releases/bootstrap/b | bash
#
# It installs the one server app zip named below, checked against the SHA-256 written into this
# file (not against the release signature: the owner runs this by hand, this one time). It does
# what Update does to the folders: the running version becomes app.previous/node.previous (Go back
# still works), the new one moves in, data/ and backups/ are never touched. It also installs git
# and pnpm, which Build release needs. Every later version is a signed release as before.
set -euo pipefail

BASE=https://raw.githubusercontent.com/maplelite/kichicreator-releases/bootstrap
ZIP_NAME=kichicreator-server-linux-x64.zip
# Filled in by the admin when the zip is built (tools/release/make-bootstrap.sh).
ZIP_SHA256=a20d22ca625b57bda0444d9c20ea5407989d4e0eca39c2aa5c3f042e035c8c87
# pnpm 10.28.0 (package.json "packageManager"), the standalone Linux binary.
PNPM_URL=https://github.com/pnpm/pnpm/releases/download/v10.28.0/pnpm-linux-x64
PNPM_SHA256=348e863d17a62411a65f900e8d91395acabae9e9237653ccc3c36cb385965f28
APP=/var/lib/kichicreator
USER_NAME=kichicreator

say() { printf '%s\n' "$*"; }
die() { printf 'STOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run it as root (sign in as root in the VNC console)."
printf '%s' "$ZIP_SHA256" | grep -Eqx '[0-9a-f]{64}' || die "this script has no checksum filled in. Tell the admin."
[ -x "$APP/kichicreator-server" ] || die "no server app in $APP. This is for a VPS set up with install.sh."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

say "1/5 Installing git and unzip..."
command -v git >/dev/null && command -v unzip >/dev/null || {
  apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git unzip >/dev/null
}

say "2/5 Installing pnpm..."
if ! command -v pnpm >/dev/null; then
  curl -fsSL -o "$WORK/pnpm" "$PNPM_URL"
  [ "$(sha256sum "$WORK/pnpm" | awk '{print $1}')" = "$PNPM_SHA256" ] || die "pnpm did not match its checksum. Nothing was changed."
  install -m 755 "$WORK/pnpm" /usr/local/bin/pnpm
fi

say "3/5 Downloading the server app..."
for i in 0 1 2 3; do curl -fsSL "$BASE/zip.part$i" >> "$WORK/$ZIP_NAME"; done
[ "$(sha256sum "$WORK/$ZIP_NAME" | awk '{print $1}')" = "$ZIP_SHA256" ] || die "the download did not match its checksum. Nothing was changed."
mkdir "$WORK/unpacked"
unzip -q "$WORK/$ZIP_NAME" -d "$WORK/unpacked"
TOP="$(find "$WORK/unpacked" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
[ -n "$TOP" ] && [ -d "$TOP/app" ] && [ -d "$TOP/node" ] || die "the zip does not hold the program. Nothing was changed."

say "4/5 Stopping the server (players are saved)..."
systemctl stop kichicreator

say "5/5 Putting the new version in place..."
rm -rf "$APP/app.previous" "$APP/node.previous" "$APP/update"
mv "$APP/app" "$APP/app.previous"
mv "$APP/node" "$APP/node.previous"
cp -a "$TOP/app" "$TOP/node" "$APP/"
# The launcher program is outside app/ and is replaced too (as install.sh does).
cp -a "$TOP/kichicreator-server" "$APP/kichicreator-server"
chmod 755 "$APP/kichicreator-server"
mkdir -p "$APP/data/private-keys"
chmod 700 "$APP/data/private-keys"
chown -R "$USER_NAME:$USER_NAME" "$APP"
systemctl start kichicreator

say ""
say "Done. The server is starting (a minute or two)."
say "Next: open your website, Server tab, and follow the tutorial from step 6."
