set -eu
mkdir -p identity/kwin/plugins
/usr/lib/qt6/moc -I/usr/include/kwin dispatch.cpp -o dispatch.moc
g++ -std=c++23 -fPIC -I/usr/include/kwin -I/usr/include/KF6/KConfigCore -I/usr/include/KF6 $(printf " -I%s" /usr/include/KF6/*/) dispatch.cpp -lkwin -lKF6ConfigCore $(pkg-config --cflags --libs Qt6Gui Qt6Core Qt6DBus Qt6Qml Qt6Quick Qt6Widgets) -shared -o identity/kwin/plugins/capsfixture.so
