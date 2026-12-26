#pragma once
#include <QQuickFramebufferObject>
#include <QVariantMap>
#include <QDBusAbstractAdaptor>
#include <QDBusObjectPath>
#include <mpv/client.h>
#include <memory>

class FrameNotifier : public QObject {
    Q_OBJECT
signals:
    void frame();
    void initialized(QString device);
    void failed();
};

class Player : public QQuickFramebufferObject {
    Q_OBJECT
    Q_PROPERTY(double position READ position NOTIFY tick)
    Q_PROPERTY(double duration READ duration NOTIFY changed)
    Q_PROPERTY(bool paused READ paused NOTIFY changed)
    Q_PROPERTY(bool ended READ ended NOTIFY changed)
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)
    Q_PROPERTY(QString failure READ failure NOTIFY changed)
    Q_PROPERTY(QVariantList tracks READ tracks NOTIFY tracksChanged)
    Q_PROPERTY(QString decoder READ decoder NOTIFY changed)
    Q_PROPERTY(bool appleAvd READ appleAvd CONSTANT)
    Q_PROPERTY(QString rendererName READ rendererName NOTIFY changed)
    Q_PROPERTY(bool integrated MEMBER integrated NOTIFY integrationChanged)
    Q_PROPERTY(bool previousAvailable MEMBER previousAvailable NOTIFY navigationChanged)
    Q_PROPERTY(bool nextAvailable MEMBER nextAvailable NOTIFY navigationChanged)
    Q_PROPERTY(QUrl source READ source WRITE setSource NOTIFY sourceChanged)
public:
    static void prepareDecoder();
    bool appleAvd() const;
    Player();
    ~Player() override;
    Renderer *createRenderer() const override;
    QUrl source() const { return current; }
    void setSource(const QUrl &url);
    double position() const { return seconds; }
    double duration() const { return length; }
    bool paused() const { return stopped; }
    bool ended() const { return finished; }
    bool loaded() const { return ready; }
    QString failure() const { return problem; }
    QString decoder() const { return hw; }
    QString rendererName() const { return gpu; }
    QVariantList tracks() const { return languages; }
    Q_INVOKABLE void play(bool on);
    Q_INVOKABLE void seek(double pos);
    Q_INVOKABLE void configure(QString key, QString value);
    Q_INVOKABLE bool subtitle();
    Q_INVOKABLE void track(QString type, int id);
    Q_INVOKABLE void open();
    Q_INVOKABLE void reveal();
    Q_INVOKABLE void remember(bool enabled);
    Q_INVOKABLE void restore(bool enabled);
    void surfaceReady(QString renderer);
    void renderError();
    bool integrated = true, previousAvailable = false, nextAvailable = false;
    double gain = 1, speed = 1;
    QString currentTitle;
signals:
    void changed();
    void sourceChanged();
    void tick();
    void tracksChanged();
    void started();
    void reachedEnd();
    void integrationChanged();
    void navigationChanged();
    void externalVolume(double level);
    void externalRate(double rate);
    void navigate(int direction);
    void seeked(qlonglong time);
private:
    std::shared_ptr<mpv_handle> core;
    std::shared_ptr<FrameNotifier> frames;
    QUrl current;
    bool stopped = true, finished = false, ready = false, surface = false, published = false;
    bool resumeEnabled = false;
    bool restoringSurface = false, resumePlaying = false, pauseOnOpen = false;
    double resumeTime = 0;
    quint64 serial = 0, pauseRequest = 0, loadRequest = 0, openRequest = 0;
    quint64 observations = 0, seekRequest = 0, positionRequest = 0;
    qint64 expectedEntry = -1, activeEntry = -1;
    bool seeking = false;
    double seconds = 0, length = 0;
    QVariantList languages;
    QString problem, hw, gpu;
    void events();
    void load();
    void updateBus();
    void notifyBus(const QVariantMap &changes);
    bool command(const QStringList &args, quint64 request = 0);
    void loadError(int error);
    void observeFile();
    void propertyChanged(quint64 id, const mpv_event_property &property);
    void refreshTracks(const mpv_node &tracks);
    QString key() const;
};

class MediaRoot : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(QString Identity READ identity CONSTANT)
    Q_PROPERTY(QString DesktopEntry READ desktop CONSTANT)
    Q_PROPERTY(bool CanQuit READ yes CONSTANT)
    Q_PROPERTY(bool CanRaise READ yes CONSTANT)
    Q_PROPERTY(bool HasTrackList READ no CONSTANT)
    Q_PROPERTY(QStringList SupportedUriSchemes READ schemes CONSTANT)
    Q_PROPERTY(QStringList SupportedMimeTypes READ types CONSTANT)
    Player *p;
public:
    explicit MediaRoot(Player *player) : QDBusAbstractAdaptor(player), p(player) {}
    QString identity() const { return "Caelestia Media"; }
    QString desktop() const { return "caelestia-photos"; }
    bool yes() const { return true; }
    bool no() const { return false; }
    QStringList schemes() const { return {"file"}; }
    QStringList types() const { return {"video/mp4","video/webm","video/x-matroska","audio/mpeg","audio/flac"}; }
public slots:
    void Quit();
    void Raise();
};

class MediaKeys : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ status)
    Q_PROPERTY(double Rate READ rate WRITE setRate)
    Q_PROPERTY(double MinimumRate READ slow CONSTANT)
    Q_PROPERTY(double MaximumRate READ fast CONSTANT)
    Q_PROPERTY(double Volume READ volume WRITE setVolume)
    Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(qlonglong Position READ pos)
    Q_PROPERTY(bool CanPlay READ yes)
    Q_PROPERTY(bool CanPause READ yes)
    Q_PROPERTY(bool CanSeek READ seekable)
    Q_PROPERTY(bool CanControl READ yes)
    Q_PROPERTY(bool CanGoNext READ next)
    Q_PROPERTY(bool CanGoPrevious READ previous)
    Player *p;
public:
    explicit MediaKeys(Player *player) : QDBusAbstractAdaptor(player), p(player) {
        connect(player, &Player::seeked, this, &MediaKeys::Seeked);
    }
    QString status() const { return !p->loaded() || p->ended() ? "Stopped" : p->paused() ? "Paused" : "Playing"; }
    bool yes() const { return true; }
    bool next() const { return p->nextAvailable; }
    bool previous() const { return p->previousAvailable; }
    bool seekable() const { return p->duration() > 0; }
    double slow() const { return .25; }
    double fast() const { return 3; }
    double volume() const { return p->gain; }
    double rate() const { return p->speed; }
    void setVolume(double v) { emit p->externalVolume(qBound(0.,v,1.)); }
    void setRate(double v) { emit p->externalRate(qBound(slow(),v,fast())); }
    qlonglong pos() const { return qRound64(p->position()*1000000); }
    QVariantMap metadata() const;
public slots:
    void Play() { p->play(true); }
    void Pause() { p->play(false); }
    void PlayPause() { p->play(p->paused() || p->ended()); }
    void Stop() { Pause(); p->seek(0); }
    void Next() { if (next()) emit p->navigate(1); }
    void Previous() { if (previous()) emit p->navigate(-1); }
    void Seek(qlonglong offset) { p->seek(p->position()+offset/1e6); }
    void SetPosition(QDBusObjectPath track, qlonglong position);
signals:
    void Seeked(qlonglong position);
};
