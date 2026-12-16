#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
name="Total Jingle Bells"
app="$name.app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
output="$name-$version.dmg"
mount="/Volumes/$name"
[[ ! -e "$mount" ]] || { echo "Сначала извлеките диск $name"; exit 1; }
export PYTHONPATH="$PWD/.build/dmgtools"
python3 -c 'import ds_store, mac_alias' 2>/dev/null || python3 -m pip install --target "$PYTHONPATH" ds-store==1.3.4 mac-alias==2.2.4
swift -module-cache-path "$PWD/.build/modules" Packaging/Background.swift
work=$(mktemp -d "$PWD/.build/installer.XXXXXX")
hdiutil create -size 40m -fs HFS+ -volname "$name" "$work/RW.dmg"
hdiutil attach -nobrowse -noautoopen -mountpoint "$mount" "$work/RW.dmg"
trap 'hdiutil detach "$mount"' EXIT
ditto "$app" "$mount/$app"
ln -s /Applications "$mount/Applications"
mkdir "$mount/.background"
tiffutil -cathidpicheck .build/scene-{1,2}.tiff -out "$mount/.background/Winter.tiff"
cp "$app/Contents/Resources/AppIcon.icns" "$mount/.VolumeIcon.icns"
SetFile -a C "$mount"
python3 Packaging/Layout.py "$mount"
bless --folder "$mount" --openfolder "$mount"
hdiutil detach "$mount"
trap - EXIT
hdiutil convert "$work/RW.dmg" -format UDZO -o "$work/final.dmg"
hdiutil verify "$work/final.dmg"
mv "$work/final.dmg" "$output"
