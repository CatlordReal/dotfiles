#include <wayland_server.h>
#include <wayland/seat.h>
#include <pointer_input.h>
#include <plugin.h>
#include <QProcess>
#include <sys/pidfd.h>
#include <unistd.h>
#include <keyboard_input.h>
#include <xkb.h>
#include <QTimer>
#include <QCoreApplication>
#include <QFileInfo>
#include <QPointer>
#include <window.h>
#include <workspace.h>
#include <linux/input-event-codes.h>
#include <QFile>
#include <QTimer>
#include <workspace.h>
#include <window.h>
#include <linux/input-event-codes.h>
static int parentOf(int pid){
 QFile f(QString("/proc/%1/stat").arg(pid));if(!f.open(QFile::ReadOnly))return -1;
 auto s=f.readAll();return s.mid(s.lastIndexOf(')')+2).split(' ').value(1).toInt();
}
class Witness:public KWin::Plugin {
 int fd=-1,pid=-1;
public:
 Witness(){
 auto t=new QTimer(this);
 connect(t,&QTimer::timeout,this,[this]{
 if(qEnvironmentVariable("WAYLAND_DISPLAY")!="caps-private" || !qEnvironmentVariable("XDG_RUNTIME_DIR").startsWith("/tmp/caps-private-") || !QCoreApplication::arguments().contains("--virtual") || !KWin::input()->devices().isEmpty())return;
 if(qEnvironmentVariable("CAPS_TEST_CLIENT")=="/legacy8/bin/java" && !KWin::waylandServer()->seat()->hasPointer()) KWin::waylandServer()->seat()->setHasPointer(true);
 auto w=KWin::workspace()->activeWindow();
 if(!w||!w->surface()||w->pid()<=0)return;
 auto exe=[](int p){return QFileInfo(QString("/proc/%1/exe").arg(p)).canonicalFilePath();};
 QFile f("/tmp/leader");if(!f.open(QFile::ReadOnly))return;
 int leader=f.readAll().trimmed().toInt();if(leader<2||exe(leader)!="/usr/bin/prismlauncher")return;
 int p=w->pid();
 if(p==leader && QFile::exists("/tmp/cancel-launcher")){w->closeWindow();return;}
 if(exe(p)!=qEnvironmentVariable("CAPS_TEST_CLIENT") || parentOf(p)!=leader ||
 QFileInfo(QString("/proc/%1/cwd").arg(p)).canonicalFilePath()!="/home/test/prism/instances/Lab/minecraft")return;
 if(fd<0){
 fd=pidfd_open(p,0);if(fd<0)return;
 pid=p;qApp->setProperty("capsPrivatePid",qlonglong(pid));qApp->setProperty("capsPrivateFd",fd);
 fprintf(stderr,"EXACT GAME LEASE\n");QFile("/tmp/admitted").open(QFile::WriteOnly);}
 if(p!=pid)return;
 if(QFile::exists("/tmp/close-game")){QFile::rename("/tmp/close-game","/tmp/closing");w->closeWindow();return;}
 if(qEnvironmentVariable("CAPS_TEST_CLIENT")=="/legacy8/bin/java"){
  bool first=QFile::rename("/out/single","/out/first-reviewed");
  if(first||QFile::rename("/out/world","/out/second-reviewed")){
   auto rect=w->clientGeometry();
   if(rect.width()!=854||rect.height()!=480){fprintf(stderr,"SEAT size=%g,%g\n",rect.width(),rect.height());return;}
   auto time=[](){return std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch());};
   auto ptr=KWin::input()->pointer();
   ptr->processMotionAbsolute(rect.topLeft()+QPointF(427,first?234:100),time());ptr->processFrame();
   for(int n=0;n<(first?2:4);n++)QTimer::singleShot(300+65*n,this,[this,n,time,origin=QPointer<KWin::Window>(w)]{
     if(!origin||origin!=KWin::workspace()->activeWindow()||origin->pid()!=pid||!KWin::input()->devices().isEmpty())return;
     auto ptr=KWin::input()->pointer();ptr->processButton(BTN_LEFT,n%2?KWin::PointerButtonState::Released:KWin::PointerButtonState::Pressed,time());ptr->processFrame();});
   return;
  }
 }
 if(QFile::rename("/tmp/snap","/tmp/snapping")){
 auto k=KWin::input()->keyboard();
 for(auto state:{KWin::KeyboardKeyState::Pressed,KWin::KeyboardKeyState::Released})
 k->processKey(KEY_F2,state,std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch()),nullptr);
 QFile::rename("/tmp/snapping","/tmp/snapped");return;}
 if(!QFile::exists("/tmp/press")|| !QFile::rename("/tmp/press","/tmp/dispatching"))return;
 auto k=KWin::input()->keyboard();
 auto locked=[&](){return k->xkb()->lockedModifiers().testFlag(KWin::Xkb::Lock);};
 auto key=[&](KWin::KeyboardKeyState s){k->processKey(KEY_CAPSLOCK,s,std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch()),nullptr);};
 int initial=locked();
 key(KWin::KeyboardKeyState::Pressed);
 int held=locked();
 key(KWin::KeyboardKeyState::Repeated);
 key(KWin::KeyboardKeyState::Released);
 fprintf(stderr,"SEAT before=%d held=%d after=%d\n",int(initial),int(held),int(locked()));
 QFile::rename("/tmp/dispatching","/tmp/pressed");
 }); t->start(100);
 }
};
class Factory: public KWin::PluginFactory {
 Q_OBJECT
 Q_PLUGIN_METADATA(IID PluginFactory_iid FILE "fixture.json")
 Q_INTERFACES(KWin::PluginFactory)
public:
 std::unique_ptr<KWin::Plugin> create() const override {return std::make_unique<Witness>();}
};
#include "dispatch.moc"
