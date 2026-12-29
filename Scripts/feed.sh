#!/bin/bash
set -euo pipefail
app=build/v070/Build/Products/Release/HALO.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
number=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
tag="v$version"
if [[ ${1:-stable} == beta ]]; then tag=halo-beta; fi
image="HALO-$version.dmg"
sign=(build/v070/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update --account local.halo.notch.updates)
attributes=$("${sign[@]}" "build/$image")
cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel><title>HALO</title>
<item><title>HALO $version</title>
<sparkle:version>$number</sparkle:version>
<sparkle:shortVersionString>$version</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
<description>Новые виджеты, высокие карточки, управление загрузками и конвертация изображений на файловой полке.</description>
<enclosure url="https://github.com/cldwarr/HALO/releases/download/$tag/$image" type="application/octet-stream" $attributes />
</item></channel></rss>
XML
"${sign[@]}" build/appcast.xml
"${sign[@]}" --verify build/appcast.xml
