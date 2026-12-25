#!/bin/bash
# Builds ../Handio.apk. Needs JDK 17+ and an Android SDK with a platform and build-tools (34 or newer).
set -eu
cd "$(dirname "$0")"
SDK=${ANDROID_HOME:-$HOME/Library/Android/sdk}
[ -d "$SDK/platforms" ] || { echo "Android SDK not found. Install Android Studio or set ANDROID_HOME."; exit 1; }
A=$(ls -d "$SDK"/platforms/android-3[4-9]* | sort -V | tail -1)/android.jar
export PATH="${JAVA_HOME:+$JAVA_HOME/bin:}$(ls -d "$SDK"/build-tools/3[4-9]* | sort -V | tail -1):$PATH"
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir "$D/classes"
javac -nowarn -Xlint:-options -source 8 -target 8 -classpath "$A:core.jar" -d "$D/classes" Main.java
jar cf "$D/code.jar" -C "$D/classes" .
d8 --release --min-api 29 --lib "$A" --output "$D" "$D/code.jar" core.jar
aapt package -f -M AndroidManifest.xml -S res -I "$A" -F "$D/p.apk"
(cd "$D"; aapt add p.apk classes.dex >/dev/null; zipalign -f 4 p.apk aligned.apk)
K="$HOME/.palm-debug.jks"
[ -e "$K" ] || keytool -genkeypair -keystore "$K" -storepass android -keypass android -alias palm -keyalg RSA -dname CN=Palm -validity 3650
apksigner sign --ks "$K" --ks-pass pass:android --v4-signing-enabled false --out ../Handio.apk "$D/aligned.apk"
apksigner verify ../Handio.apk && echo "Built Handio.apk"
