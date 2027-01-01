set -eu
ulimit -c 0
S=$PWD
trial=$(dirname "$(realpath "$0")")
p=${PRISM_ROOT:?set PRISM_ROOT to the local Prism data directory}
R=$(mktemp -d /tmp/caps-private-XXXXXXXX)
echo "$R"
test "$(findmnt -n -T "$R" -o FSTYPE|tail -1)" = tmpfs
cp "$S"/{Bind,Legacy,Modern,Next}.class "$S/java-lib.sh" "$R"
mkdir -m700 "$R/runtime"
cat > "$R/test" <<'END'
set -eu
export PRISM_LIB=/libs
source ./java-lib.sh
export TEST_Legacy="$legacy" TEST_Modern="$modern" TEST_Next="$next" CAPS_ROOT="$PWD" CAPS_TEST_CLIENT="$(readlink -f /usr/bin/java)"
mkdir -m1777 /tmp/.X11-unix
dbus-run-session -- timeout 32 "$TEST_KWIN" --virtual --xwayland --width 640 --height 480 --socket caps-private --no-global-shortcuts --no-kactivities --exit-with-session '/usr/bin/sleep 14'
END
kwin=/usr/bin/kwin_wayland
extra=()
case "${1:-stock}" in
 stock) ;;
 prod|seam|exit) kwin=/trial/kwin_wayland; mode=$1; if [[ "$mode" = exit ]]; then mode=seam; fi
 extra=(--ro-bind "$S/build/bin" /trial --ro-bind "$trial/$mode" /candidate --setenv LD_LIBRARY_PATH /candidate:/trial --setenv KWIN_MC_CAPS_OPT_IN 6.8.3)
 if [[ "$1" = exit ]];then extra+=(--setenv CAPS_EXIT_TEST 1);fi;;
 *) exit 2;;
esac
bwrap --unshare-all --new-session --die-with-parent --clearenv "${extra[@]}" --setenv TEST_KWIN "$kwin" --ro-bind /usr /usr --ro-bind /etc/fonts /etc/fonts --ro-bind /etc/passwd /etc/passwd --ro-bind /etc/group /etc/group --ro-bind /etc/java-openjdk /etc/java-openjdk --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib /lib64 --dev /dev --proc /proc --tmpfs /tmp --bind "$R" /home/test --bind "$R/runtime" "$R" --ro-bind "$S/native" /home/test/native --ro-bind "$S/identity" /driver --ro-bind "$p/libraries" /libs --remount-ro / --setenv PATH /usr/bin --setenv HOME /home/test --setenv XDG_RUNTIME_DIR "$R" --setenv DBUS_SYSTEM_BUS_ADDRESS unix:path=/no-system --setenv __EGL_VENDOR_LIBRARY_FILENAMES /usr/share/glvnd/egl_vendor.d/50_mesa.json --setenv __GLX_VENDOR_LIBRARY_NAME mesa --setenv QT_PLUGIN_PATH /driver --setenv XWAYLAND_NO_GLAMOR 1 --setenv KWIN_COMPOSE Q --setenv QT_QUICK_BACKEND software --setenv LIBGL_ALWAYS_SOFTWARE 1 --chdir /home/test /bin/bash test > "$R/log" 2>&1
grep -E 'SEAT |WITNESS |EXIT |CROSS |FINISH|BATCH DONE' "$R/log"|head -30
