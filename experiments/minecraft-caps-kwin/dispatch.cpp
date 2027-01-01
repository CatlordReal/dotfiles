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
class Witness: public KWin::Plugin {
public:
 QPointer<KWin::Window> last;
 int step=0,fd=-1;
 QProcess child;
 void advance(){
  if(step==6){fprintf(stderr,"BATCH DONE\n");return;}
  auto env=QProcessEnvironment::systemEnvironment();
  fprintf(stderr,"Fixture ready DISPLAY=%d WAYLAND=%d devices=%lld\n",env.value("DISPLAY").startsWith(":"),env.value("WAYLAND_DISPLAY")=="caps-private",(long long)KWin::input()->devices().size());
  if(!env.value("DISPLAY").startsWith(":") || env.value("WAYLAND_DISPLAY")!="caps-private" || !KWin::input()->devices().isEmpty())return;
  QString label=QStringList{"Legacy","Modern","Next"}[step/2];
  env.insert("SDL_VIDEO_DRIVER","x11");
  if(step%2==0 && qEnvironmentVariableIsSet("CAPS_EXIT_TEST"))env.insert("CAPS_FIXTURE_EXIT","1");
  child.setProcessEnvironment(env);
  child.setWorkingDirectory(env.value("CAPS_ROOT"));
  child.start(env.value("CAPS_TEST_CLIENT"),{"-XX:ActiveProcessorCount=2","-Xmx256m","-Djava.library.path="+env.value("CAPS_ROOT")+"/native","-cp",env.value("TEST_"+label),label});
 }
 Witness(){
 if(!qEnvironmentVariable("XDG_RUNTIME_DIR").startsWith("/tmp/caps-private-") || !QCoreApplication::arguments().contains("--virtual") || !KWin::input()->devices().isEmpty())return;
 child.setProcessChannelMode(QProcess::ForwardedChannels);
 connect(&child,&QProcess::started,this,[this]{
  if(step%2==0){
    fd=pidfd_open(child.processId(),0);
    if(fd<0)return;
    qApp->setProperty("capsPrivatePid",child.processId());
    qApp->setProperty("capsPrivateFd",fd);
  }
 });
 connect(&child,&QProcess::finished,this,[this](int code,QProcess::ExitStatus){
  qApp->setProperty("capsPrivatePid",QVariant());
  qApp->setProperty("capsPrivateFd",QVariant());
  if(fd>=0){close(fd);fd=-1;}
  fprintf(stderr,"FINISH step=%d code=%d\n",step,code);
  ++step;QTimer::singleShot(150,this,[this]{advance();});
 });
 QTimer::singleShot(1200,this,[this]{advance();});
 auto timer=new QTimer(this);
 QObject::connect(timer,&QTimer::timeout,this,[this]{
 if(qEnvironmentVariable("WAYLAND_DISPLAY")!="caps-private" || !qEnvironmentVariable("XDG_RUNTIME_DIR").startsWith("/tmp/caps-private-") || !QCoreApplication::arguments().contains("--virtual") || !KWin::input()->devices().isEmpty())return;
 auto *w=KWin::workspace()->activeWindow();
 if(!w||w==last||!w->surface()||w->pid()<=0)return;
 auto exe=QFileInfo(QString("/proc/%1/exe").arg(w->pid())).canonicalFilePath();
 if(w->pid()!=child.processId() || exe!=qEnvironmentVariable("CAPS_TEST_CLIENT"))return; bool game=step%2==0;
 last=w;
 QTimer::singleShot(260,this,[this,game,origin=last]{
 if(!origin || origin->pid()!=child.processId() || origin!=last || last!=KWin::workspace()->activeWindow()||!KWin::input()->devices().isEmpty())return;
 auto k=KWin::input()->keyboard();
 auto locked=[&](){return k->xkb()->lockedModifiers().testFlag(KWin::Xkb::Lock);};
 auto key=[&](KWin::KeyboardKeyState s){k->processKey(KEY_CAPSLOCK,s,std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch()),nullptr);};
 if(!game && qEnvironmentVariableIsSet("CAPS_EXIT_TEST")){int prior=locked();key(KWin::KeyboardKeyState::Released);fprintf(stderr,"CROSS release before=%d after=%d\n",prior,int(locked()));}
 int initial=locked();
 key(KWin::KeyboardKeyState::Pressed);
 int held=locked();
 if(game && qEnvironmentVariableIsSet("CAPS_EXIT_TEST")){fprintf(stderr,"EXIT before=%d held=%d\n",initial,held);return;}
 if(game)key(KWin::KeyboardKeyState::Repeated);
 key(KWin::KeyboardKeyState::Released);
 fprintf(stderr,"SEAT game=%d before=%d held=%d after=%d\n",int(game),initial,held,int(locked()));
 });
 });timer->start(100);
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
