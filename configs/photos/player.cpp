#include "player.h"
#include <mpv/render_gl.h>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QFileDialog>
#include <QDir>
#include <QDesktopServices>
#include <QGuiApplication>
#include <QCryptographicHash>
#include <QSettings>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <QOpenGLFramebufferObject>
#include <QQuickWindow>
#include <QQuickOpenGLUtils>
#include <QProcess>
#include <QDebug>
#include <cmath>
#include <cstring>
#include <iterator>

// Scope VA-API selection to this process before Qt or libmpv starts threads.
// Match the J293 decoder via sysfs, never an arbitrary videoN (e.g. the ISP).
static bool avd = false;
void Player::prepareDecoder() {
    QFile machine("/proc/device-tree/compatible");
    if (!machine.open(QIODevice::ReadOnly) || !machine.readAll().split('\0').contains("apple,j293")) return;
    const auto path = QFileInfo(QFileInfo("/proc/self/exe").symLinkTarget()).absolutePath()+"/avd";
    const QFileInfo driver(path+"/asahi_drv_video.so");
    if (!driver.isFile() || !driver.isReadable() || path.contains(':')) return;
    const QDir device("/sys/bus/platform/devices/269070000.video-codec");
    const QFileInfo media("/dev/media/by-path/platform-269070000.video-codec-media-controller");
    const auto node = media.canonicalFilePath();
    if (!node.startsWith("/dev/media") || !device.exists(QFileInfo(node).fileName())
        || !media.isReadable() || !media.isWritable()) return;
    const QDir video(device.filePath("video4linux"));
    for (const auto &name : video.entryList({"video*"},QDir::Dirs)) {
        QFile model(video.filePath(name+"/name"));
        QFileInfo capture("/dev/"+name);
        if (!model.open(QIODevice::ReadOnly) || model.readAll().trimmed()!="avd"
            || !capture.isReadable() || !capture.isWritable()) continue;
        avd = qputenv("LIBVA_DRIVER_NAME","asahi")
            && qputenv("LIBVA_DRIVERS_PATH",QFile::encodeName(path))
            && qputenv("LIBVA_V4L2_REQUEST_MEDIA_PATH",QFile::encodeName(node));
        break;
    }
}

bool Player::appleAvd() const { return avd; }

static auto bus() { return QDBusConnection::sessionBus(); }
static QString service() { return "org.mpris.MediaPlayer2.caelestia.instance" + QString::number(qApp->applicationPid()); }
static const auto object = "/org/mpris/MediaPlayer2";
static QString identifier(const QUrl &path) {
    return "/org/mpris/MediaPlayer2/file_" + QCryptographicHash::hash(path.toEncoded(), QCryptographicHash::Sha256).toHex();
}
// mpv owns the event data until the next mpv_wait_event().
static mpv_node field(const mpv_node &map, const char *key) {
    if (map.format == MPV_FORMAT_NODE_MAP) {
        const auto *fields = map.u.list;
        for (int i = 0; i < fields->num; ++i)
            if (std::strcmp(fields->keys[i],key) == 0) return fields->values[i];
    }
    return {};
}

class VideoSurface : public QQuickFramebufferObject::Renderer {
    std::shared_ptr<mpv_handle> core;
    mpv_render_context *ctx = nullptr;
    bool attempted = false, redrawBuffer = true, failed = false;
    std::shared_ptr<FrameNotifier> frames;
    static void *resolve(void *, const char *name) {
        return reinterpret_cast<void *>(QOpenGLContext::currentContext()->getProcAddress(name));
    }
    static void redraw(void *data) {
        emit static_cast<FrameNotifier *>(data)->frame();
    }
public:
    VideoSurface(std::shared_ptr<mpv_handle> handle, std::shared_ptr<FrameNotifier> notify)
        : core(std::move(handle)), frames(std::move(notify)) {}
    ~VideoSurface() override {
        if (ctx) {
            mpv_render_context_set_update_callback(ctx,nullptr,nullptr);
            mpv_render_context_free(ctx);
        }
    }
    QOpenGLFramebufferObject *createFramebufferObject(const QSize &size) override {
        // A newly allocated texture also needs the last video frame while paused.
        redrawBuffer = true;
        return Renderer::createFramebufferObject(size);
    }
    void render() override {
        auto *gl = QOpenGLContext::currentContext()->functions();
        QQuickOpenGLUtils::resetOpenGLState();
        if (!attempted && core) {
            attempted = true;
            mpv_opengl_init_params init{resolve,nullptr};
            auto *wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
            mpv_render_param args[] = {
                {MPV_RENDER_PARAM_API_TYPE, const_cast<char *>(MPV_RENDER_API_TYPE_OPENGL)},
                {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &init},
                {wayland ? MPV_RENDER_PARAM_WL_DISPLAY : MPV_RENDER_PARAM_INVALID,
                 wayland ? wayland->display() : nullptr}, {MPV_RENDER_PARAM_INVALID,nullptr}
            };
            if (mpv_render_context_create(&ctx,core.get(),args) < 0) {
                emit frames->failed();
            } else {
                mpv_render_context_set_update_callback(ctx,redraw,frames.get());
                QString device = reinterpret_cast<const char *>(gl->glGetString(GL_RENDERER));
                emit frames->initialized(device);
            }
        }
        auto *fbo = framebufferObject();
        fbo->bind();
        if (ctx) {
            mpv_opengl_fbo dest{int(fbo->handle()),fbo->width(),fbo->height(),0};
            int flip = 0, block = 0;
            mpv_render_param args[] = {
                {MPV_RENDER_PARAM_OPENGL_FBO,&dest}, {MPV_RENDER_PARAM_FLIP_Y,&flip},
                {MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME,&block}, {MPV_RENDER_PARAM_INVALID,nullptr}
            };
            const auto flags = mpv_render_context_update(ctx);
            if (redrawBuffer || (flags & MPV_RENDER_UPDATE_FRAME)) {
                const int result = mpv_render_context_render(ctx,args);
                redrawBuffer = result < 0;
                if (redrawBuffer && !failed) {
                    failed = true;
                    emit frames->failed();
                }
            }
        } else {
            gl->glClearColor(0,0,0,1);
            gl->glClear(GL_COLOR_BUFFER_BIT);
        }
        QQuickOpenGLUtils::resetOpenGLState();
    }
};

Player::Player() {
    frames.reset(new FrameNotifier,[](FrameNotifier *n){n->deleteLater();});
    connect(frames.get(),&FrameNotifier::frame,this,[this]{update();},Qt::QueuedConnection);
    connect(frames.get(),&FrameNotifier::initialized,this,&Player::surfaceReady,Qt::QueuedConnection);
    connect(frames.get(),&FrameNotifier::failed,this,&Player::renderError,Qt::QueuedConnection);
    if (auto h = mpv_create()) core.reset(h,mpv_terminate_destroy);
    auto h = core.get();
    if (!h) { problem = "mpv"; return; }
    for (auto *key : {"config","load-scripts","input-default-bindings","input-vo-keyboard","osc","access-references","ytdl","terminal"})
        mpv_set_option_string(h,key,"no");
    mpv_set_option_string(h,"vo","libmpv");
    if (avd) mpv_set_option_string(h,"hwdec-codecs","h264,hevc,vp9");
    // Qt must not block its render thread. Ask mpv to request frames at target time.
    mpv_set_option_string(h,"video-timing-offset","0");
    mpv_set_option_string(h,"volume-max","100");
    mpv_set_option_string(h,"keep-open","yes");
    mpv_set_option_string(h,"audio-display","embedded-first");
    mpv_set_option_string(h,"osd-level","0");
    mpv_set_option_string(h,"idle","yes");
    mpv_set_option_string(h,"pause","yes");
    mpv_set_option_string(h,"sub-auto","exact");
    if (mpv_initialize(h)<0) { problem = "libmpv"; core.reset(); return; }
    new MediaRoot(this);
    auto keys = new MediaKeys(this);
    connect(this,&Player::integrationChanged,this,&Player::updateBus);
    connect(this,&Player::changed,this,[this,keys] {
        updateBus();
        if (published) notifyBus({{"PlaybackStatus",keys->status()},{"Metadata",keys->metadata()},
                                  {"CanSeek",keys->seekable()},{"CanGoNext",nextAvailable},{"CanGoPrevious",previousAvailable}});
    });
    mpv_set_wakeup_callback(h,[](void *ctx) {
        auto p = static_cast<Player *>(ctx);
        QMetaObject::invokeMethod(p,&Player::events,Qt::QueuedConnection);
    },this);
}

Player::~Player() {
    if (core) mpv_set_wakeup_callback(core.get(),nullptr,nullptr);
    integrated = false;
    updateBus();
}
QQuickFramebufferObject::Renderer *Player::createRenderer() const {
    return new VideoSurface(core,frames);
}
void Player::surfaceReady(QString device) {
    // Freeing an active mpv render context disables its video output. A new
    // scene graph needs a fresh load, preserving the session's pause and time.
    if (surface && ready) {
        restoringSurface = true;
        resumeTime = seconds;
        resumePlaying = !stopped && !finished;
        ready = false;
    }
    surface = true;
    gpu = device;
    problem.clear();
    emit changed();
    if (!current.isEmpty()) load();
}
void Player::renderError() {
    problem = "OpenGL";
    if (core) command({"set","pause","yes"});
    emit changed();
}
bool Player::command(const QStringList &args, quint64 request) {
    if (!core) return false;
    QList<QByteArray> encoded;
    QList<const char *> ptr;
    for (const auto &s : args) encoded.append(s.toUtf8());
    for (const auto &s : std::as_const(encoded)) ptr.append(s.constData());
    ptr.append(nullptr);
    const int result = mpv_command_async(core.get(),request,ptr.data());
    if (result < 0) qWarning() << "mpv" << args.first() << mpv_error_string(result);
    return result >= 0;
}
void Player::setSource(const QUrl &url) {
    if (current == url || (!url.isEmpty() && !url.isLocalFile())) return;
    if (ready) remember(resumeEnabled);
    current = url;
    currentTitle = QFileInfo(url.toLocalFile()).fileName();
    ready = finished = false;
    pauseOnOpen = restoringSurface = false;
    length = seconds = 0;
    stopped = true;
    languages.clear();
    hw.clear();
    if (surface) problem.clear();
    emit tick(); emit tracksChanged(); emit sourceChanged(); emit changed();
    load();
}
enum Observation { Duration, Position, Paused, Ended, Tracks, Hardware, Title };
static constexpr struct {
    const char *name;
    mpv_format format;
} observedProperties[] = {
    {"duration", MPV_FORMAT_DOUBLE}, {"time-pos", MPV_FORMAT_DOUBLE},
    {"pause", MPV_FORMAT_FLAG}, {"eof-reached", MPV_FORMAT_FLAG},
    {"track-list", MPV_FORMAT_NODE}, {"hwdec-current", MPV_FORMAT_STRING},
    {"media-title", MPV_FORMAT_STRING},
};

void Player::load() {
    if (!surface || !core) return;
    if (observations) {
        for (size_t i = 0; i < std::size(observedProperties); ++i)
            mpv_unobserve_property(core.get(),observations+i);
        observations = 0;
    }
    expectedEntry = activeEntry = -1;
    loadRequest = seekRequest = positionRequest = pauseRequest = 0;
    seeking = false;
    if (current.isEmpty()) {command({"stop"});return;}
    pauseRequest = ++serial;
    if (!command({"set","pause","yes"},pauseRequest)) loadError(MPV_ERROR_COMMAND);
}
void Player::loadError(int error) {
    ready = restoringSurface = false;
    expectedEntry = -1;
    problem = QString::fromUtf8(mpv_error_string(error));
    emit changed();
}
void Player::observeFile() {
    // Re-register to obtain an initial snapshot even when consecutive files
    // have identical durations or tracks. Never synchronously query the core.
    observations = serial+1;
    for (const auto &prop : observedProperties) {
        int rc = mpv_observe_property(core.get(),++serial,prop.name,prop.format);
        if (rc < 0) {loadError(rc);return;}
    }
}
void Player::propertyChanged(quint64 id, const mpv_event_property &property) {
    if (!observations || expectedEntry < 0 || activeEntry != expectedEntry ||
        id < observations || id-observations >= std::size(observedProperties)) return;
    const auto kind = id-observations;
    auto *data = property.format == observedProperties[kind].format ? property.data : nullptr;
    switch (kind) {
    case Duration: {
        const double value = data ? *static_cast<double *>(data) : 0.;
        if (ready && length == value) return;
        length = value;
        const bool first = !ready;
        ready = true;
        emit changed();
        if (first) {
            if (restoringSurface) {
                restoringSurface = false;
                if (resumeTime > 0) seek(resumeTime);
                play(resumePlaying);
            } else {
                emit started();
            }
            pauseOnOpen = false;
        }
        break;
    }
    case Position:
        if (data) {seconds = *static_cast<double *>(data);emit tick();}
        break;
    case Paused:
        if (data && stopped != bool(*static_cast<int *>(data))) {
            stopped = *static_cast<int *>(data);
            emit changed();
        }
        break;
    case Ended:
        if (data && finished != bool(*static_cast<int *>(data))) {
            finished = *static_cast<int *>(data);
            emit changed();
            if (finished) {
                remember(resumeEnabled);
                emit reachedEnd();
            }
        }
        break;
    case Tracks:
        if (data) refreshTracks(*static_cast<mpv_node *>(data));
        break;
    case Hardware:
    case Title: {
        auto value = data ? QString::fromUtf8(*static_cast<char **>(data)) : QString();
        if (kind == Title && value.isEmpty()) value = QFileInfo(current.toLocalFile()).fileName();
        auto &target = kind == Hardware ? hw : currentTitle;
        if (target != value) {target=value;emit changed();}
        break;
    }
    }
}
void Player::events() {
    auto h = core.get();
    while (auto e = mpv_wait_event(h,0)) {
        if (e->event_id == MPV_EVENT_NONE) return;
        const auto id = e->reply_userdata;
        if (e->event_id == MPV_EVENT_COMMAND_REPLY) {
            if (!id) {
                if (e->error < 0) qWarning() << "mpv command:" << mpv_error_string(e->error);
            } else if (id == openRequest) {
                openRequest = 0;
                if (e->error >= 0) QProcess::startDetached(qApp->applicationFilePath(),QStringList{});
                else qWarning() << "mpv pause:" << mpv_error_string(e->error);
            } else if (id == pauseRequest) {
                pauseRequest = 0;
                if (e->error < 0) {loadError(e->error);continue;}
                loadRequest = ++serial;
                if (!command({"loadfile",current.toLocalFile(),"replace"},loadRequest))
                    loadError(MPV_ERROR_COMMAND);
            } else if (id == loadRequest) {
                loadRequest = 0;
                if (e->error < 0) {loadError(e->error);continue;}
                const auto &result = static_cast<mpv_event_command *>(e->data)->result;
                const auto entry = field(result,"playlist_entry_id");
                if (entry.format != MPV_FORMAT_INT64) {loadError(MPV_ERROR_COMMAND);continue;}
                expectedEntry = entry.u.int64;
            } else if (id == seekRequest) {
                seekRequest = 0;
                seeking = e->error >= 0;
                if (!seeking) qWarning() << "mpv seek:" << mpv_error_string(e->error);
            }
        } else if (current.isEmpty()) {
            continue;
        } else if (e->event_id == MPV_EVENT_START_FILE) {
            activeEntry = static_cast<mpv_event_start_file *>(e->data)->playlist_entry_id;
        } else if (e->event_id == MPV_EVENT_FILE_LOADED) {
            if (expectedEntry >= 0 && activeEntry == expectedEntry && !observations) observeFile();
        } else if (e->event_id == MPV_EVENT_END_FILE) {
            auto end = static_cast<mpv_event_end_file *>(e->data);
            if (end->playlist_entry_id == expectedEntry && end->reason == MPV_END_FILE_REASON_ERROR)
                loadError(end->error);
        } else if (e->event_id == MPV_EVENT_PROPERTY_CHANGE) {
            propertyChanged(id,*static_cast<mpv_event_property *>(e->data));
        } else if (e->event_id == MPV_EVENT_PLAYBACK_RESTART && ready && seeking) {
            seeking = false;
            positionRequest = ++serial;
            if (mpv_get_property_async(h,positionRequest,"time-pos",MPV_FORMAT_DOUBLE) < 0)
                positionRequest = 0;
        } else if (e->event_id == MPV_EVENT_GET_PROPERTY_REPLY && id && id == positionRequest) {
            positionRequest = 0;
            if (e->error < 0 || !ready) continue;
            const auto *pos = static_cast<mpv_event_property *>(e->data);
            if (pos->format == MPV_FORMAT_DOUBLE && pos->data) {
                seconds = *static_cast<double *>(pos->data);
                emit tick();
                emit seeked(qRound64(seconds*1e6));
            }
        }
    }
}
void Player::play(bool on) {
    if (!ready || (on && (pauseOnOpen || openRequest))) return;
    if (on && finished && !seekRequest && !seeking && !positionRequest) seek(0);
    command({"set","pause",on?"no":"yes"});
}
void Player::seek(double pos) {
    if (!ready || !std::isfinite(pos) || length<=0) return;
    pos = qBound(0.,pos,length);
    const auto request = ++serial;
    if (command({"seek",QString::number(pos,'f',3),"absolute+exact"},request)) {
        seekRequest = request;
        positionRequest = 0;
        seeking = false;
    }
}
void Player::configure(QString name, QString value) {
    static const QStringList allowed{"volume","mute","speed","hwdec","sub-font-size","sub-delay","audio-delay",
        "sub-visibility","video-rotate","video-unscaled","panscan","deinterlace","audio-pitch-correction"};
    if (!allowed.contains(name)) return;
    if (name=="hwdec" && avd && value!="no") value="vaapi,vaapi-copy";
    if (name=="volume") {gain=qBound(0.,value.toDouble()/100.,1.);notifyBus({{"Volume",gain}});}
    if (name=="speed") {speed=qBound(.25,value.toDouble(),3.);notifyBus({{"Rate",speed}});}
    command({"set",name,value});
}
void Player::refreshTracks(const mpv_node &tracks) {
    if (tracks.format != MPV_FORMAT_NODE_ARRAY) return;
    QVariantList list;
    int count = qMin(256,tracks.u.list->num);
    for(int i=0;i<count;i++) {
        const auto &track = tracks.u.list->values[i];
        auto text = [&](const char *key) {
            const auto v = field(track,key);
            return v.format == MPV_FORMAT_STRING ? QString::fromUtf8(v.u.string) : QString();
        };
        const auto kind = text("type");
        if (kind!="audio" && kind!="sub") continue;
        const auto id = field(track,"id");
        if (id.format != MPV_FORMAT_INT64) continue;
        const auto selected = field(track,"selected");
        const auto label = (text("title")+"  "+text("lang")).trimmed();
        list << QVariantMap{{"type",kind},{"id",int(id.u.int64)},{"label",label},
                            {"codec",text("codec")},{"active",selected.format == MPV_FORMAT_FLAG && selected.u.flag}};
    }
    if (languages!=list) {languages=list;emit tracksChanged();}
}
void Player::track(QString type,int id) {
    if (type=="audio"||type=="sub")
        command({"set",type=="audio"?"aid":"sid",id>0?QString::number(id):"no"});
}
bool Player::subtitle() {
    if (!ready) return false;
    const auto entry = expectedEntry;
    auto path = QFileDialog::getOpenFileName(nullptr,{},QFileInfo(current.toLocalFile()).absolutePath(),
        "Subtitles (*.srt *.ass *.ssa *.vtt *.sub *.idx)");
    return !path.isEmpty() && ready && expectedEntry == entry && command({"sub-add",path,"select"});
}
void Player::open() {
    if (openRequest) return;
    if (current.isEmpty() || !core) {
        QProcess::startDetached(qApp->applicationFilePath(),QStringList{});
        return;
    }
    // A second library window can launch its own player. Wait for the pause
    // acknowledgement, including when Ctrl+O arrives during the first load.
    openRequest = ++serial;
    if (command({"set","pause","yes"},openRequest)) pauseOnOpen = !ready;
    else openRequest = 0;
}
void Player::reveal() {
    if (!current.isEmpty()) QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(current.toLocalFile()).absolutePath()));
}
QString Player::key() const { return "position/" + identifier(current).section('_',1); }
void Player::remember(bool enabled) {
    resumeEnabled = enabled;
    if (!enabled || !ready) return;
    QSettings s;
    if (finished) s.remove(key());
    else if (seconds >= 5 && length-seconds>5) s.setValue(key(),seconds);
}
void Player::restore(bool enabled) {
    resumeEnabled = enabled;
    if (!enabled || !ready) return;
    double v = QSettings().value(key(),0.).toDouble();
    if (v>0 && v<length-5) seek(v);
}
void Player::updateBus() {
    const bool want = integrated && ready;
    if (want==published) return;
    if (want) {
        auto b = bus();
        if (!b.registerObject(object,this,QDBusConnection::ExportAdaptors)) return;
        published = b.registerService(service());
        if (!published) b.unregisterObject(object);
    } else {
        bus().unregisterService(service());
        bus().unregisterObject(object);
        published=false;
    }
}
void Player::notifyBus(const QVariantMap &changes) {
    if (!published) return;
    auto msg=QDBusMessage::createSignal(object,"org.freedesktop.DBus.Properties","PropertiesChanged");
    msg << QString("org.mpris.MediaPlayer2.Player") << changes << QStringList();
    bus().send(msg);
}
void MediaRoot::Raise() { if (p->window()) p->window()->requestActivate(); }
void MediaRoot::Quit() { if (p->window()) p->window()->close(); }
QVariantMap MediaKeys::metadata() const {
    return {{"mpris:trackid",QVariant::fromValue(QDBusObjectPath(identifier(p->source())))},
        {"mpris:length",qRound64(p->duration()*1e6)},{"xesam:title",p->currentTitle},
        {"xesam:url",p->source().toString()}};
}
void MediaKeys::SetPosition(QDBusObjectPath track, qlonglong position) {
    if (track.path()==identifier(p->source())) p->seek(position/1e6);
}
