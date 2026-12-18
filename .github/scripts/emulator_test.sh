#!/usr/bin/env bash
# VERSI DEMO: install APK di emulator (tanpa login), lalu ambil screenshot beberapa halaman.
APK="$1"
PKG="id.iuranrtdemo.iuran_rt"
mkdir -p shots

adb install -r "$APK" || exit 1
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
sleep 25
adb exec-out screencap -p > shots/01_buka.png

dump() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml ui.xml >/dev/null 2>&1
}

# cari titik tengah EditText ke-n
edit_xy() {
  dump
  python3 - "$1" <<'PY'
import re, sys
try:
    x = open('ui.xml', encoding='utf-8').read()
except Exception:
    sys.exit(0)
n = int(sys.argv[1])
b = re.findall(r'class="android\.widget\.EditText"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x)
if len(b) > n:
    a = list(map(int, b[n]))
    print((a[0] + a[2]) // 2, (a[1] + a[3]) // 2)
PY
}

# cari titik tengah elemen yang text / content-desc mengandung kata
teks_xy() {
  dump
  python3 - "$1" <<'PY'
import re, sys
try:
    x = open('ui.xml', encoding='utf-8').read()
except Exception:
    sys.exit(0)
kata = sys.argv[1].lower()
for node in re.findall(r'<node [^>]*>', x):
    t = re.search(r' text="([^"]*)"', node)
    d = re.search(r'content-desc="([^"]*)"', node)
    isi = ((t.group(1) if t else '') + ' ' + (d.group(1) if d else '')).lower()
    if kata in isi:
        m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
        if m:
            a = list(map(int, m.groups()))
            print((a[0] + a[2]) // 2, (a[1] + a[3]) // 2)
            break
PY
}

ketuk() {
  P=$(teks_xy "$1")
  if [ -n "$P" ]; then adb shell input tap $P; sleep 4; return 0; fi
  echo "Tidak menemukan: $1"; return 1
}

sleep 5
adb exec-out screencap -p > shots/02_beranda.png

i=3
for menu in "Data Warga" "Peta Rumah" "Rincian Iuran" "Pembayaran" "Pengeluaran" "Laporan" "Pengaturan"; do
  if ketuk "$menu"; then
    sleep 3
    adb exec-out screencap -p > "shots/0${i}_${menu// /_}.png"
    adb shell input keyevent 4
    sleep 3
  fi
  i=$((i+1))
  # menu bawah mungkin perlu di-scroll
  adb shell input swipe 500 1600 500 1100 300
  sleep 1
done

adb logcat -d | grep -iE "flutter|AndroidRuntime" | tail -n 300 > shots/logcat.txt || true
pidof_out=$(adb shell pidof "$PKG")
echo "PID aplikasi: $pidof_out"
exit 0
