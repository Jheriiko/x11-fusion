#!/bin/bash
W="$GITHUB_WORKSPACE"
INF="$W/informe2.txt"
echo "=== PARTE A: lorie.aar con com.termux de anfitrión ===" > "$INF"
cd "$W" || exit 0
git clone -q --recurse-submodules https://github.com/termux/termux-x11 x11 >> "$W/parteA.log" 2>&1
cd x11 || { echo "no pude clonar termux-x11" >> "$INF"; exit 0; }
git checkout -q 1a7f6db >> "$W/parteA.log" 2>&1
git submodule update --init --recursive -q >> "$W/parteA.log" 2>&1
sed -i 's/applicationId "com.termux.x11"/applicationId "com.termux"/' lorie-app/build.gradle
sed -i 's/ext.targetApplicationId = "com.termux.x11"/ext.targetApplicationId = "com.termux"/' shell-loader/build.gradle
grep -n 'applicationId\|targetApplicationId' lorie-app/build.gradle shell-loader/build.gradle >> "$INF"
chmod +x gradlew
./gradlew assembleDebug --no-daemon --console=plain > "$W/parteA-gradle.log" 2>&1
RC=$?
echo "gradle (parte A) terminó con código $RC" >> "$INF"
if [ -f lorie/build/outputs/aar/lorie-debug.aar ]; then
  mkdir -p "$W/out"
  cp lorie/build/outputs/aar/lorie-debug.aar "$W/out/"
  ls -la "$W/out/lorie-debug.aar" >> "$INF"
else
  echo "NO se generó el AAR. Últimas líneas:" >> "$INF"
  tail -40 "$W/parteA-gradle.log" >> "$INF"
fi
echo >> "$INF"
echo "=== Uso de androidx.lifecycle / androidx en el código de lorie ===" >> "$INF"
grep -rhn "import androidx\." lorie/src lorie-app/src --include=*.java --include=*.kt 2>/dev/null \
  | sed 's/^[0-9]*://' | sort | uniq -c | sort -rn | head -40 >> "$INF"
exit 0
