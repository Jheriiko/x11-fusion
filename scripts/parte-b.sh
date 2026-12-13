#!/bin/bash
W="$GITHUB_WORKSPACE"
INF="$W/informe2.txt"
{
  echo
  echo "=== PARTE B: Termux limpio + AAR ==="
} >> "$INF"
[ -f "$W/out/lorie-debug.aar" ] || { echo "Sin AAR: no se puede hacer la parte B." >> "$INF"; exit 0; }

cd "$W" || exit 0
git clone -q --depth 1 --branch v0.119.0-beta.3 https://github.com/termux/termux-app base >> "$W/parteB.log" 2>&1
[ -d base ] || { echo "no pude clonar termux-app" >> "$INF"; exit 0; }
cd base
echo "--- gradle.properties de Termux ---" >> "$INF"
cat gradle.properties >> "$INF"
echo "--- wrapper de Termux ---" >> "$INF"
cat gradle/wrapper/gradle-wrapper.properties >> "$INF"

mkdir -p app/libs
cp "$W/out/lorie-debug.aar" app/libs/
cp gradle.properties "$W/gp.orig"

# manifiesto: la Application de lorie choca con la de Termux
python3 - << 'PY'
import re
p = 'app/src/main/AndroidManifest.xml'
s = open(p, encoding='utf-8').read()
if 'xmlns:tools=' not in s:
    s = s.replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
if 'tools:replace=' not in s:
    s = re.sub(r'<application\b', '<application tools:replace="android:name"', s, count=1)
open(p, 'w', encoding='utf-8').write(s)
PY

cp app/build.gradle "$W/app-build.gradle.orig"
cat > "$W/snippet.tpl" << 'TPL_EOF'

// ---- prueba x11 ----
repositories {
    flatDir { dirs 'libs' }
}
configurations.all {
    resolutionStrategy {
        eachDependency { d ->
            if (d.requested.group == 'androidx.lifecycle') d.useVersion('LIFEVER')
        }
    }
}
android {
    packagingOptions {
        pickFirst 'META-INF/*.kotlin_module'
    }
}
configurations.all {
    exclude group: 'org.jetbrains.kotlin', module: 'kotlin-stdlib-jdk7'
    exclude group: 'org.jetbrains.kotlin', module: 'kotlin-stdlib-jdk8'
}
dependencies {
    implementation(name: 'lorie-debug', ext: 'aar')
    implementation "org.jetbrains.kotlin:kotlin-stdlib:KOTVER"
    implementation "androidx.lifecycle:lifecycle-viewmodel-ktx:LIFEVER"
    implementation "androidx.preference:preference:PREFVER"
}
TPL_EOF

AAPT2="$ANDROID_HOME/build-tools/34.0.0/aapt2"
OK_ANY=0

variante() {
  NAME="$1"; KOT="$2"; LIFE="$3"; PREF="$4"; CSDK="$5"; HELP="$6"
  {
    echo
    echo "######## VARIANTE $NAME (kotlin $KOT, lifecycle $LIFE, preference $PREF, compileSdk $CSDK, parche HelpActivity $HELP) ########"
  } >> "$INF"
  git checkout -q -- app/src/main/java/com/termux/app/activities/HelpActivity.java
  if [ "$HELP" = 1 ]; then
    sed -i '/setAppCacheEnabled/d' app/src/main/java/com/termux/app/activities/HelpActivity.java
  fi
  cp "$W/gp.orig" gradle.properties
  sed -i 's/^minSdkVersion=.*/minSdkVersion=24/' gradle.properties
  sed -i "s/^compileSdkVersion=.*/compileSdkVersion=$CSDK/" gradle.properties
  cp "$W/app-build.gradle.orig" app/build.gradle
  sed "s/KOTVER/$KOT/g; s/LIFEVER/$LIFE/g; s/PREFVER/$PREF/g" "$W/snippet.tpl" >> app/build.gradle
  chmod +x gradlew
  ./gradlew :app:assembleDebug --no-daemon --console=plain \
      -Pandroid.aapt2FromMavenOverride="$AAPT2" > "$W/gradle-$NAME.log" 2>&1
  RC=$?
  echo "gradle terminó con código $RC" >> "$INF"
  if [ "$RC" = 0 ]; then
    OK_ANY=1
    APK="$(find app/build/outputs/apk -name '*.apk' | head -1)"
    echo "APK: $APK ($(du -h "$APK" | cut -f1))" >> "$INF"
    echo "librerías nativas de x11 en el APK:" >> "$INF"
    unzip -l "$APK" 2>/dev/null | grep -i 'libXlorie' >> "$INF"
    echo "componentes de x11 en el manifiesto fusionado:" >> "$INF"
    MM="$(find app/build -name AndroidManifest.xml -path '*merged_manifests*' | head -1)"
    echo "($MM)" >> "$INF"
    grep -o 'android:name="com.termux.x11[^"]*"' "$MM" 2>/dev/null | sort -u >> "$INF"
    grep -o 'android:name="[^"]*Application[^"]*"' "$MM" 2>/dev/null | sort -u >> "$INF"
    echo "clases de x11 en el dex:" >> "$INF"
    for d in $(unzip -Z1 "$APK" | grep '^classes.*\.dex$'); do
      unzip -p "$APK" "$d" | strings | grep -m2 'com/termux/x11/MainActivity' | sed "s/^/$d: /" >> "$INF"
    done
  else
    echo "--- bloque 'What went wrong' ---" >> "$INF"
    grep -n -A22 'What went wrong' "$W/gradle-$NAME.log" | head -60 >> "$INF"
    echo "--- primeras líneas de error ---" >> "$INF"
    grep -n -A4 -m10 'error:' "$W/gradle-$NAME.log" | cut -c1-300 >> "$INF"
    grep -n -m10 -E 'ERROR|Execution failed|Manifest merger|Duplicate|Could not' "$W/gradle-$NAME.log" | cut -c1-300 >> "$INF"
    echo "--- dependencyInsight lifecycle-runtime-ktx ---" >> "$INF"
    ./gradlew :app:dependencyInsight --dependency lifecycle-runtime-ktx \
        --configuration debugRuntimeClasspath --no-daemon --console=plain \
        -Pandroid.aapt2FromMavenOverride="$AAPT2" 2>&1 | head -50 >> "$INF"
  fi
}

variante Y1 1.8.22 2.5.1 1.2.1 34 1
if [ "$OK_ANY" = 0 ]; then variante Y2 1.8.22 2.3.1 1.1.1 34 1; fi
exit 0
