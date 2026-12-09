#!/bin/sh
# Baut multitheme_<version>_all.deb (Debian, Ubuntu, Kubuntu ... mit Plasma 6).
# Das Widget landet systemweit unter /usr/share/plasma/plasmoids, dazu der Befehl "multitheme".
#     ./build-deb.sh [VERSION]      (Standard: Version aus metadata.json)
set -eu
cd "$(dirname "$0")"
ID=org.multitheme.switcher
SRC=plasmoid/$ID
VERSION=${1:-$(python3 -c "import json; print(json.load(open('$SRC/metadata.json'))['KPlugin']['Version'])")}
python3 po/compile.py >/dev/null

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
DEST="$STAGE/usr/share/plasma/plasmoids/$ID"
mkdir -p "$DEST" "$STAGE/usr/bin" "$STAGE/usr/share/doc/multitheme" "$STAGE/DEBIAN"
cp -r "$SRC/metadata.json" "$SRC/contents" "$DEST/"
find "$DEST" -name __pycache__ -prune -exec rm -rf {} +
chmod 755 "$DEST/contents/code/multitheme"
cat > "$STAGE/usr/bin/multitheme" <<SH
#!/bin/sh
exec python3 /usr/share/plasma/plasmoids/$ID/contents/code/multitheme "\$@"
SH
chmod 755 "$STAGE/usr/bin/multitheme"
cp LICENSE "$STAGE/usr/share/doc/multitheme/copyright"
cp README.md "$STAGE/usr/share/doc/multitheme/"

SIZE=$(du -sk --exclude=DEBIAN "$STAGE" | cut -f1)
cat > "$STAGE/DEBIAN/control" <<CTRL
Package: multitheme
Version: $VERSION
Section: kde
Priority: optional
Architecture: all
Installed-Size: $SIZE
Maintainer: Epiklal <86473518+Epiklal@users.noreply.github.com>
Homepage: https://github.com/Epiklal/multitheme
Depends: python3, plasma-workspace (>= 4:6.0)
Recommends: kdialog
Description: switch between several complete KDE Plasma desktops
 Multitheme saves several complete Plasma "worlds" - panels, widgets,
 wallpaper, colors, icons, accent color, terminal settings and autostart -
 and switches between them with one click from a panel widget or with the
 "multitheme" command.
CTRL
find "$STAGE" -type d -exec chmod 755 {} +
find "$STAGE/usr" -type f ! -perm -u+x -exec chmod 644 {} +
mkdir -p dist
dpkg-deb --root-owner-group -Zxz --build "$STAGE" "dist/multitheme_${VERSION}_all.deb" >/dev/null
echo "dist/multitheme_${VERSION}_all.deb"
