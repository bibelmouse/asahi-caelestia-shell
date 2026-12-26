#include <QtQuick>
#include "ambient.h"
#include <QtNetwork/QLocalSocket>
#include <QtNetwork/QLocalServer>
#include <QtDBus>
#include <unistd.h>
#include <time.h>
#include <cmath>
#include <array>

static QByteArray readFile(const QString &path) {
    QFile f(path);
    return f.open(QFile::ReadOnly)?f.read(1024*1024+1):QByteArray();
}
static bool atomicWrite(const QString &path,const QByteArray &v) {
    QSaveFile f(path);
    return v.size()<=1024*1024 && f.open(QFile::WriteOnly) &&
        f.setPermissions(QFile::ReadOwner|QFile::WriteOwner) && f.write(v)==v.size() && f.commit();
}

class Bridge : public QObject {
    Q_OBJECT
public:
    bool runtime=false, blocked=true;
    QString profile=qEnvironmentVariable("CAELESTIA_PROFILE");
    QString dir=QDir::homePath()+"/.config/caelestia-touch";
    QString config, palette, diagnostics=qEnvironmentVariable("XDG_RUNTIME_DIR")+"/caelestia-touch.json";
    QQuickView view;
    QLocalSocket panel, hypr;
    QFileSystemWatcher watch;
    QTimer beat, render, debounce;
    QByteArray previous,loadedConfig;
    QElapsedTimer connectionGrace;
    QVariantMap data;
    int frames=0,level=0;
    double lastCpu=-1;
    QElapsedTimer fps;
    Q_INVOKABLE QString load(QString kind) {
        QString path=kind=="import"?dir+"/export.json":kind=="backup"?config+".bak":config;
        auto raw=readFile(path);
        if(kind=="current")loadedConfig=raw;
        if(raw.size()>1024*1024)return "!";
        return QString::fromUtf8(raw);
    }
    Q_INVOKABLE bool save(QString json,QString previousGood,bool exporting) {
        if(runtime)return false;
        if(exporting)return atomicWrite(dir+"/export.json",json.toUtf8());
        QLockFile lock(dir+"/write.lock");
        if(!lock.tryLock(100))return false;
        if(loadedConfig!=readFile(config))return false;
        if(!atomicWrite(config+".bak",previousGood.toUtf8())||!atomicWrite(config,json.toUtf8()))return false;
        loadedConfig=json.toUtf8();return true;
    }
    Q_INVOKABLE bool russian(){
        auto settings=QJsonDocument::fromJson(readFile(profile+"/config/caelestia/shell.json")).object();
        auto lang=settings["general"].toObject()["language"].toString();
        return lang.isEmpty()||lang=="auto"?QLocale::system().language()==QLocale::Russian:lang.startsWith("ru");
    }
    Q_INVOKABLE QString folder(){return dir;}
    Q_INVOKABLE QVariantMap colours(){
        return QJsonDocument::fromJson(readFile(palette)).object()["colours"].toObject().toVariantMap();
    }
    Q_INVOKABLE void context(int index,int mode){data["profile"]=index;data["mode"]=mode;}
    Q_INVOKABLE void report(QString text){data["error"]=text.left(256);qWarning().noquote()<<text;}
    Q_INVOKABLE void requestFrame(int v){
        level=qBound(0,v,255);
        if(runtime&&!render.isActive())render.start();
    }
// An optional local mirror for the editor. No disk copies of the frame or touches.
    QLocalServer mirror;
    QLocalSocket viewer;
    QPointer<QLocalSocket> client;
    bool testingTouch=false;
    Q_INVOKABLE void observe(bool enabled,bool touches){
        if(runtime)return;
        if(!enabled){viewer.disconnectFromServer();return;}
        if(viewer.state()==QLocalSocket::UnconnectedState)
            viewer.connectToServer(qEnvironmentVariable("XDG_RUNTIME_DIR")+"/caelestia-touch-live");
        viewer.write(touches?"T":"V",1);
    }
    void sendPreview(){
        if(client&&client->bytesToWrite()<256000&&!previous.isEmpty()){
            QImage frame((const uchar*)previous.constData(),2008,60,QImage::Format_RGB32);
            QByteArray png;QBuffer buffer(&png);buffer.open(QIODevice::WriteOnly);
            frame.save(&buffer,"PNG",10);client->write("I"+png.toBase64()+"\n");
        }
    }
    void setupMirror(){
        if(runtime){
            auto path=qEnvironmentVariable("XDG_RUNTIME_DIR")+"/caelestia-touch-live";
            QLocalServer::removeServer(path);
            mirror.setSocketOptions(QLocalServer::UserAccessOption);
            mirror.listen(path);
            connect(&mirror,&QLocalServer::newConnection,this,[this]{
                auto c=mirror.nextPendingConnection();
                if(client){c->deleteLater();return;}
                client=c;
                connect(c,&QLocalSocket::readyRead,this,[this,c]{
                    auto command=c->readAll();testingTouch=command.endsWith("T");
                    emit input("RESET");sendPreview();
                });
                connect(c,&QLocalSocket::disconnected,this,[this,c]{client=nullptr;testingTouch=false;c->deleteLater();emit input("RESET");});
            });
        }else{
            connect(&viewer,&QLocalSocket::readyRead,this,[this]{
                while(viewer.canReadLine()){
                    auto line=viewer.readLine().trimmed();
                    if(line.startsWith('I'))emit preview("data:image/png;base64,"+QString::fromLatin1(line.mid(1)));
                    if(line.startsWith("T "))emit input(QString::fromLatin1(line));
                }
            });
        }
    }
    void hardwareLine(){
        auto line=panel.readLine().trimmed();
        if(line=="L 0"){previous.clear();requestFrame(level);}
        if(line.startsWith("S "))data["slots"]=line.mid(2).toInt();
        if(testingTouch&&client&&line.startsWith("T ")){
            if(!blocked&&client->bytesToWrite()<64000)client->write(line+"\n");
            return;
        }
        emit input(QString::fromLatin1(line));
    }
    void capture(){
        if(!sinceShell.isValid())return;
        if(!runtime||panel.state()!=QLocalSocket::ConnectedState)return;
        if(panel.bytesToWrite()>500000){render.start();return;}
        QElapsedTimer timer;timer.start();
        QImage img=view.grabWindow().convertToFormat(QImage::Format_RGB32);
        if(img.size()!=QSize(2008,60)){qCritical()<<"Invalid panel image"<<img.size();QCoreApplication::exit(2);return;}
        QByteArray raw((const char*)img.constBits(),img.sizeInBytes());
        if(blocked)raw.fill(0);
        if(raw!=previous){
            panel.write("F",1);panel.write(raw);previous=raw;frames++;sendPreview();
        }
        char b[2]={'B',char(blocked?0:level)};
        panel.write(b,2);
        data["renderMs"]=timer.nsecsElapsed()/1000000.;
    }
#include "monitor.inc"
#include "audio.inc"
    QProcess backendStatus;
    Q_INVOKABLE void checkBackend(){
        if(runtime||backendStatus.state()!=QProcess::NotRunning)return;
        auto bin=profile+"/config/caelestia/bin/caelestia-touch-backend";
        backendStatus.start("/usr/bin/bash",{bin,"status"});
    }
    QLocalSocket shell;
    QElapsedTimer sinceShell;
    QString shellSocket=qEnvironmentVariable("XDG_RUNTIME_DIR")+"/caelestia-touch-shell";
    void keyboardLevel(){
        const QString path="/sys/class/leds/kbd_backlight/";
        bool valid=false;
        int maximum=readFile(path+"max_brightness").trimmed().toInt();
        int raw=readFile(path+"brightness").trimmed().toInt(&valid);
        data["keyboard"]=(valid&&raw>=0&&maximum>0)?qBound(0.,double(raw)/maximum,1.):-1.;
    }
    void receive(){
        while(shell.canReadLine()){
            auto msg=QJsonDocument::fromJson(shell.readLine()).object();
            if(!msg["blocked"].isBool())continue;
            sinceShell.start();
            blocked=msg["blocked"].toBool();
            for(auto key:{"blocked","track","artist","art","progress","duration","canSeek","mediaSerial","playing","volume","mute","retina","night","autoLight","wifi","bluetooth","powerMode","lux","idle","recording","captureBusy","captureMic"})
                data[key]=msg[key].toVariant();
            emit updated(data);
            if(runtime && (previous.isEmpty()||(blocked&&level)))requestFrame(blocked?0:level);
        }
    }
    void checkShell(){
        if(shell.state()==QLocalSocket::UnconnectedState&&QFile::exists(shellSocket))shell.connectToServer(shellSocket);
        if(runtime&&(!sinceShell.isValid()||sinceShell.elapsed()>5000)){
            if(!blocked){blocked=true;data["blocked"]=true;emit updated(data);requestFrame(0);}
            if((sinceShell.isValid()?sinceShell.elapsed():connectionGrace.elapsed())>9000)
                QCoreApplication::exit(6);
        }
    }
    Q_INVOKABLE bool act(QString a,QString target,QString command){
        if(!runtime||testingTouch||blocked||!sinceShell.isValid()||sinceShell.elapsed()>5000||getuid()==0)return false;
        auto exec=[](QString program,QStringList args){return QProcess::startDetached(program,args);};
        auto dsp=[exec](QString s){return exec("/usr/bin/hyprctl",{"dispatch","hl.dsp."+s});};
        if(a=="windows"||a=="app")return dsp("window.cycle_next({})");
        if(a=="layout")return exec("/usr/bin/hyprctl",{"switchxkblayout","all","next"});
        if(a=="previousDesk"||a=="nextDesk")a="desk:"+QString::number(qBound(1,data["desk"].toInt()+(a=="nextDesk"?1:-1),99));
        if(QRegularExpression("^desk:[1-9][0-9]?$").match(a).hasMatch())return dsp("focus({workspace=\""+a.mid(5)+"\"})");
        if(a.startsWith("key:")){
            if(!QRegularExpression("^0x[0-9a-fA-F]+$").match(target).hasMatch()||target!=data["address"].toString()||debounce.isActive())return false;
            auto shortcut=a.mid(4).split('+');auto key=shortcut.takeLast();
            if(!QRegularExpression("^[a-zA-Z0-9_]{1,32}$").match(key).hasMatch())return false;
            for(auto mod:shortcut)if(!QStringList{"CTRL","SHIFT","ALT","SUPER"}.contains(mod))return false;
            return dsp("send_shortcut({mods=\""+shortcut.join(" ")+"\",key=\""+key+"\",window=\"address:"+target+"\"})");
        }
        if(a.startsWith("command:")&&!command.isEmpty()){
            auto parts=QProcess::splitCommand(command);
            if(parts.isEmpty())return false;
            auto program=parts.takeFirst();
            if(!program.startsWith('/')||QStringList{"sudo","su","doas","pkexec"}.contains(QFileInfo(program).fileName()))return false;
            return exec(program,parts);
        }
        if(a=="keyboardDown"||a=="keyboardUp"){
            auto job=new QProcess(this);
            connect(job,&QProcess::finished,this,[this,job](int code){
                if(code)report("Keyboard illumination unavailable");
                job->deleteLater();keyboardLevel();emit updated(data);
            });
            job->start("/usr/bin/bash",{profile+"/config/caelestia/keyboard-backlight.sh",a=="keyboardUp"?"up":"down"});
            return true;
        }
        if(a.contains('\n')||a.size()>64)return false;
        return shell.write(a.toUtf8()+"\n")>0;
    }
    void desktop(){
        const auto base=qEnvironmentVariable("XDG_RUNTIME_DIR")+"/hypr/"+qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
        if(!QFile::exists(base+"/.socket2.sock"))return;
        if(hypr.state()==QLocalSocket::UnconnectedState)hypr.connectToServer(base+"/.socket2.sock");
        auto query=[base](QByteArray key){
            QLocalSocket s;s.connectToServer(base+"/.socket.sock");
            if(!s.waitForConnected(120))return QJsonDocument();
            s.write("j/"+key);s.flush();QByteArray bytes;
            while(s.waitForReadyRead(100)){bytes+=s.readAll();if(bytes.size()>1048576)return QJsonDocument();}
            return QJsonDocument::fromJson(bytes);
        };
        auto app=query("activewindow").object();
        data["app"]=app["class"].toString();
        data["appId"]=app["initialClass"].toString();
        data["title"]=app["title"].toString();
        data["address"]=app["address"].toString();
        data["desk"]=query("activeworkspace").object()["id"].toInt();
        QVariantList used;
        for(auto ws:query("workspaces").array())if(ws.toObject()["windows"].toInt())used<<ws.toObject()["id"].toInt();
        data["used"]=used;
        for(auto k:query("devices").object()["keyboards"].toArray()){
            if(k.toObject()["main"].toBool())data["layout"]=k.toObject()["active_keymap"].toString().left(2).toUpper();
        }
        emit updated(data);
    }
    qint64 suspendDelta=0;
    void refresh(){
        struct timespec boot{},mono{};
        clock_gettime(CLOCK_BOOTTIME,&boot);clock_gettime(CLOCK_MONOTONIC,&mono);
        const qint64 delta=(boot.tv_sec-mono.tv_sec)*1000+(boot.tv_nsec-mono.tv_nsec)/1000000;
        if(runtime&&suspendDelta&&delta-suspendDelta>300){
            blocked=true; data["blocked"]=true;sinceShell.invalidate();connectionGrace.restart();
            emit input("RESET");previous.clear();panel.write("R",1);
        }
        suspendDelta=delta;
        checkShell();checkBackend();keyboardLevel();
        if(hypr.state()==QLocalSocket::UnconnectedState)desktop();
        data["oled"]=readFile("/sys/class/backlight/228600000.dsi.0/actual_brightness").trimmed();
        data["kernel"]=QSysInfo::kernelVersion();
        data["connected"]=false;
        for(auto d:QDir("/sys/class/drm").entryList({"card*-DSI-1"},QDir::Dirs))
            if(readFile("/sys/class/drm/"+d+"/modes").contains("60x2008")&&readFile("/sys/class/drm/"+d+"/status").trimmed()=="connected")data["connected"]=true;
        data["input"]=readFile("/proc/bus/input/devices").contains("MacBookPro17,1 Touch Bar");
        if(runtime){
            panel.write("P",1);
            auto proc=readFile("/proc/self/stat").split(' ');
            if(proc.size()>23){
                data["rssMiB"]=proc[23].toDouble()*sysconf(_SC_PAGESIZE)/1048576.;
                double used=(proc[13].toDouble()+proc[14].toDouble())/sysconf(_SC_CLK_TCK);
                if(lastCpu>=0)data["runtimeCpu"]=100000.*(used-lastCpu)/qMax<qint64>(1,fps.elapsed());
                lastCpu=used;
            }
            data["fps"]=qRound(1000.*frames/qMax<qint64>(1,fps.restart()));frames=0;
            auto safe=data;
            for(auto key:{"title","address","track","artist","art"})safe.remove(key);
            atomicWrite(diagnostics,QJsonDocument::fromVariant(safe).toJson());
        } else {
            auto live=QJsonDocument::fromJson(readFile(diagnostics)).object();
            bool ready=QFile::exists("/run/caelestia-bar/ready")&&QFileInfo(diagnostics).lastModified().secsTo(QDateTime::currentDateTime())<7;
            data["live"]=ready;
            data["runtime"]=ready?live.toVariantMap():QVariantMap();
        }
        emit updated(data);
    }
    Q_INVOKABLE bool exportReport(){
        auto safe=data;
        for(auto key:{"title","app","appId","address","track","artist","art"})safe.remove(key);
        auto nested=safe["runtime"].toMap();
        for(auto key:{"title","app","appId","address","track","artist","art"})nested.remove(key);
        safe["runtime"]=nested;
        return atomicWrite(dir+"/diagnostics.json",QJsonDocument::fromVariant(safe).toJson());
    }
    void start(){
        connect(&backendStatus,&QProcess::finished,this,[this](int code){
            auto s=backendStatus.readAllStandardOutput().simplified().split(' ');
            data["backend"]=code?"Unavailable":QString::fromUtf8(s.value(0));
            data["installed"]=s.value(1)=="installed";emit updated(data);
        });
        connectionGrace.start();setupAudio();setupMirror();
        config=dir+"/settings.json";
        palette=profile+"/state/caelestia/scheme.json";
        QDir().mkpath(dir);
        watch.addPaths({dir,QFileInfo(palette).absolutePath()});
        connect(&watch,&QFileSystemWatcher::directoryChanged,this,[this](QString p){
            if(p==dir){if(runtime&&readFile(config)!=loadedConfig)emit reload();}
            else emit themeChanged();
        });
        debounce.setSingleShot(true); debounce.setInterval(110);
        connect(&debounce,&QTimer::timeout,this,&Bridge::desktop);
        connect(&hypr,&QLocalSocket::readyRead,this,[this]{
            while(hypr.canReadLine()){
                auto key=hypr.readLine().split('>').first();
                if(key.startsWith("windowtitle")||key.startsWith("workspace")||key.startsWith("activewindow")||key=="activelayout"||key=="openwindow"||key=="closewindow"||key=="movewindow"){emit input("RESET");debounce.start();}
            }
        });
        if(runtime){
            panel.connectToServer("/run/caelestia-bar/panel");
            if(!panel.waitForConnected(2000)){qCritical()<<panel.errorString();exit(3);}
            connect(&panel,&QLocalSocket::disconnected,this,[]{QCoreApplication::quit();});
            connect(&panel,&QLocalSocket::readyRead,this,[this]{
                while(panel.canReadLine())hardwareLine();
            });
            render.setInterval(16);render.setSingleShot(true);
            connect(&render,&QTimer::timeout,this,&Bridge::capture);
            fps.start();
        }
        connect(&shell,&QLocalSocket::readyRead,this,&Bridge::receive);
        connect(&shell,&QLocalSocket::disconnected,this,[this]{blocked=true;data["blocked"]=true;emit updated(data);requestFrame(0);});
        connect(&beat,&QTimer::timeout,this,&Bridge::refresh);
        beat.start(2000);
        view.rootContext()->setContextProperty("bridge",this);
        view.rootContext()->setContextProperty("physical",runtime);
        if(!runtime){view.resize(1100,720);view.setMinimumSize(QSize(950,620));view.setIcon(QIcon(QCoreApplication::applicationDirPath()+"/ui/caelestia-touch.svg"));}
        view.setResizeMode(QQuickView::SizeRootObjectToView);
        view.setTitle("Caelestia Touch");
        view.setSource(QUrl::fromLocalFile(QCoreApplication::applicationDirPath()+"/ui/"+(runtime?"Runtime.qml":"Main.qml")));
        if(view.status()!=QQuickView::Ready)exit(4);
        view.show();
        desktop();refresh();
        if(runtime){requestFrame(0);while(panel.canReadLine())hardwareLine();}
    }
signals:
    void reload();
    void themeChanged();
    void updated(QVariantMap values);
    void input(QString line);
    void preview(QString image);
};
int main(int argc,char **argv){
    if(geteuid()==0)return 9;
    bool runtime=argc==2&&!strcmp(argv[1],"--runtime");
    if(runtime){qputenv("QT_QPA_PLATFORM","offscreen");qputenv("QT_QUICK_BACKEND","software");qputenv("QT_SCALE_FACTOR","1");}
    QGuiApplication app(argc,argv);
    app.setDesktopFileName("caelestia-touch");
    app.setOrganizationName("Caelestia");
    app.setApplicationName("Caelestia Touch");
    qmlRegisterType<AmbientInk>("Caelestia.Touch",1,0,"AmbientInk");
    Bridge bridge;
    bridge.runtime=runtime;
    bridge.start();
    return app.exec();
}
#include "host.moc"
