adb install build/app/outputs/flutter-apk/app-release.apk
for s in 360x800 412x915; do
  adb shell wm size $s; adb shell wm density 160
  adb shell am force-stop com.malaab.malaab
  adb shell monkey -p com.malaab.malaab -c android.intent.category.LAUNCHER 1; sleep 40
  adb exec-out screencap -p > matches-$s.png
  adb shell input tap $(( ${s%x*} * 3 / 10 )) $(( ${s#*x} - 100 )); sleep 8
  adb exec-out screencap -p > champs-$s.png
done
