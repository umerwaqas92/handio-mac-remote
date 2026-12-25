#!/bin/bash
# Makes Handio.dmg for other people's Macs (Apple silicon and Intel).
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
export MACOSX_DEPLOYMENT_TARGET=14.0 CGO_ENABLED=1 GOOS=darwin
for arch in arm64:arm64 amd64:x86_64; do
  GOARCH=${arch%:*} CGO_CFLAGS="-O2 -fblocks -arch ${arch#*:}" CGO_LDFLAGS="-arch ${arch#*:}" \
    go build -buildvcs=false -trimpath -ldflags="-s -w" -o "$work/${arch%:*}" . &
done
wait
lipo -create "$work/arm64" "$work/amd64" -output "$work/Handio"
mkdir "$work/dmg"
./make-app.sh "$work/dmg/Handio.app" "$work/Handio"

# A certificate made only for Handio, kept outside the project. Using the same one for every
# release lets people keep their permissions when they update. Back this folder up.
keys="$HOME/.handio-signing"
if [ ! -e "$keys/cert.pem" ]; then
  mkdir -p "$keys"; chmod 700 "$keys"
  printf '[req]\ndistinguished_name=n\nx509_extensions=e\nprompt=no\n[n]\nCN=Handio Release\n[e]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' > "$work/req.cnf"
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$work/req.cnf" -keyout "$keys/key.pem" -out "$keys/cert.pem" 2>/dev/null
  chmod 600 "$keys/key.pem"
fi
# Sign from a throwaway keychain. macOS only looks in listed keychains, so list it while signing,
# then put the list back, even if something fails.
mine=(); while IFS= read -r k; do mine+=("$k"); done < <(security list-keychains -d user | sed 's/^ *"//;s/"$//')
chain="$work/sign.keychain-db"; pass=$(uuidgen)
/usr/bin/openssl pkcs12 -export -inkey "$keys/key.pem" -in "$keys/cert.pem" -out "$work/id.p12" -passout "pass:$pass"
security create-keychain -p "$pass" "$chain"
trap 'security list-keychains -d user -s "${mine[@]}"; security delete-keychain "$chain" 2>/dev/null || true; rm -rf "$work"' EXIT
security list-keychains -d user -s "${mine[@]}" "$chain"
security unlock-keychain -p "$pass" "$chain"
security import "$work/id.p12" -k "$chain" -P "$pass" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$pass" "$chain" >/dev/null
hash=$(/usr/bin/openssl x509 -in "$keys/cert.pem" -noout -fingerprint -sha1 | sed 's/.*=//;s/://g')
codesign --force --sign "$hash" --keychain "$chain" "$work/dmg/Handio.app"
codesign --verify --strict "$work/dmg/Handio.app"

ln -s /Applications "$work/dmg/Applications"
hdiutil create -quiet -volname Handio -srcfolder "$work/dmg" -format UDZO -ov Handio.dmg
echo "Built Handio.dmg"
