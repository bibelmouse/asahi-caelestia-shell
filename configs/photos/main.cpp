#include <QApplication>
#include <QFileSystemWatcher>
#include <QTimer>
#include <QProcess>
#include <QQuickWindow>
#include <QJsonObject>
#include <QMimeDatabase>
#include <QImageReader>
#include <QSettings>
#include <QCryptographicHash>
#include <QTemporaryDir>
#include <QStandardPaths>
#include <clocale>
#include "player.h"
#include <QCollator>
#include <QDir>
#include <QFileDialog>
#include <QJsonDocument>
#include <QJsonValue>
#include <QQuickImageProvider>
#include <QQuickAsyncImageProvider>
#include <QThreadPool>
#include <atomic>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>
#include <avif/avif.h>
#include <algorithm>
#include <memory>
#include <utility>

// The installed Qt plugins cover every associated format except AVIF.
// Only expose files already present in this window's queue to the provider.
class AvifImages final : public QQuickImageProvider {
    const QStringList paths;
public:
    explicit AvifImages(const QStringList &files) : QQuickImageProvider(Image), paths(files) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override {
        bool ok;
        int i = id.toInt(&ok);
        if (!ok || i < 0 || i >= paths.size())
            return {};
        std::unique_ptr<avifDecoder, decltype(&avifDecoderDestroy)> dec(avifDecoderCreate(), avifDecoderDestroy);
        if (!dec) return {};
        dec->maxThreads = 2;
        dec->imageSizeLimit = 64 * 1024 * 1024;
        if (avifDecoderSetIOFile(dec.get(), QFile::encodeName(paths.at(i)).constData()) != AVIF_RESULT_OK ||
            avifDecoderParse(dec.get()) != AVIF_RESULT_OK || avifDecoderNextImage(dec.get()) != AVIF_RESULT_OK)
            return {};
        auto *im = dec->image;
        QSize out(im->width, im->height);
        if (size) *size = out;
        if (!requested.isEmpty() && (out.width() > requested.width() || out.height() > requested.height())) {
            out.scale(requested, Qt::KeepAspectRatio);
            if (out.isEmpty() || avifImageScale(im, out.width(), out.height(), &dec->diag) != AVIF_RESULT_OK)
                return {};
        }
        QImage image(out, QImage::Format_RGBA8888);
        if (image.isNull()) return {};
        avifRGBImage rgb;
        avifRGBImageSetDefaults(&rgb, im);
        rgb.format = AVIF_RGB_FORMAT_RGBA;
        rgb.depth = 8;
        rgb.pixels = image.bits();
        rgb.rowBytes = image.bytesPerLine();
        if (avifImageYUVToRGB(im, &rgb) != AVIF_RESULT_OK)
            return {};
        return image;
    }
};

class VideoPosters final : public QQuickImageProvider {
    const QStringList paths;
public:
    explicit VideoPosters(const QStringList &files) : QQuickImageProvider(Image), paths(files) {}
    QImage requestImage(const QString &id, QSize *, const QSize &) override {
        bool ok;
        int n = id.toInt(&ok);
        if (!ok || n<0 || n>=paths.size()) return {};
        const auto path = paths.at(n);
        const auto uri = QUrl::fromLocalFile(path).toEncoded();
        const auto cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation);
        const QString file = QCryptographicHash::hash(uri,QCryptographicHash::Md5).toHex()+".png";
        for (auto size : {"/thumbnails/large/", "/thumbnails/normal/"}) {
            QFileInfo thumb(cache + size + file);
            if (thumb.exists() && thumb.lastModified() >= QFileInfo(path).lastModified()) {
                QImage image(thumb.filePath());
                if (!image.isNull()) return image;
            }
        }
        // Keep thumbnails local and isolated, using the same helper as Tumbler.
        QTemporaryDir tmp;
        if (tmp.isValid()) {
            const QString out = tmp.filePath("frame.png");
            QProcess job;
            job.start("/usr/bin/python",{QCoreApplication::applicationDirPath()+"/video-thumbnail",path,"256",out});
            if (job.waitForFinished(4500) && job.exitCode()==0) {
                QImage image(out);
                if (!image.isNull()) return image;
            }
        }
        QImage black(8,8,QImage::Format_RGB32);
        black.fill(Qt::black);
        return black;
    }
};

static const QStringList videos{"mkv","mp4","m4v","mov","webm","avi","mpg","mpeg","ts","mts","m2ts","flv","wmv","ogv","3gp"};
static const QStringList audio{"mp3","flac","m4a","ogg","opus","wav","aac","wma","mka","oga","aiff"};
static const QStringList images{"jpg","jpeg","jpe","png","webp","bmp","gif","tif","tiff","avif"};

static int mediaKind(const QString &ext) {
    return images.contains(ext) ? 1 : videos.contains(ext) ? 2 : audio.contains(ext) ? 3 : -1;
}

static QCollator fileOrder() {
    QCollator order(QLocale(QLocale::English));
    order.setNumericMode(true);
    order.setCaseSensitivity(Qt::CaseInsensitive);
    return order;
}

static QString localPath(const QString &name) {
    if (!name.startsWith("file:", Qt::CaseInsensitive)) return name;
    const QUrl url(name);
    if (!url.isLocalFile() || !url.host().isEmpty()) return {};
    return url.toLocalFile();
}

struct MediaQueue {
    QStringList files;
    QString current;
    QHash<QString, QString> detected;

    bool add(const QFileInfo &f, bool requested) {
        const auto path = f.absoluteFilePath();
        if (detected.contains(path)) return true;
        if (!f.isFile() || !f.isReadable()) return false;
        QString ext = f.suffix().toLower();
        if (requested) {
            const auto mime = QMimeDatabase().mimeTypeForFile(f,QMimeDatabase::MatchContent);
            const auto name = mime.name();
            if (name.startsWith("image/") || name.startsWith("video/") || name.startsWith("audio/")) {
                const auto canonical = mime.preferredSuffix().toLower();
                if (mediaKind(canonical)>0) ext = canonical;
                if (name.startsWith("video/") && !videos.contains(ext)) ext = "mkv";
                if (name.startsWith("audio/") && !audio.contains(ext)) ext = "mp3";
                if (name.startsWith("image/") && !images.contains(ext)) return false;
            } else if (name.startsWith("text/") || !f.size()) return false;
        }
        if (mediaKind(ext)<0) return false;
        detected.insert(path,ext);
        files << path;
        return true;
    }

    // Only the single-file desktop entry point expands a path to its siblings.
    void fromArguments(const QStringList &paths) {
        for (const auto &name : paths) add(QFileInfo(localPath(name)),true);
        if (files.isEmpty()) return;
        current = files.first();
        if (paths.size()!=1) return;
        const auto siblings = QFileInfo(current).dir().entryInfoList(QDir::Files | QDir::Readable, QDir::NoSort);
        const bool music = audio.contains(detected.value(current));
        for (const auto &f : siblings)
            if (audio.contains(f.suffix().toLower())==music) add(f,false);
        auto order = fileOrder();
        std::sort(files.begin(), files.end(), [&](const QString &a, const QString &b) {
            int diff = order.compare(a,b);
            return diff ? diff < 0 : a < b;
        });
    }
};

class Library : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString folder READ folder NOTIFY changed)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
    Q_PROPERTY(QVariantList places READ places CONSTANT)
    QString dir;
    MediaQueue &queue;
    QVariantList list, locations;
    QFileSystemWatcher watcher;
    QTimer debounce;
public:
    Library(MediaQueue &result, bool ru) : queue(result) {
        auto pin = [&](QString path, QString icon, QString name) {
            if (QFileInfo(path).isDir()) locations << QVariantMap{{"path",path},{"icon",icon},{"label",name}};
        };
        auto standard = [](QStandardPaths::StandardLocation key){return QStandardPaths::writableLocation(key);};
        auto home=QDir::homePath();
        pin(home,"home",ru?"Домашняя":"Home");
        pin(standard(QStandardPaths::PicturesLocation),"photo_library",ru?"Изображения":"Pictures");
        pin(standard(QStandardPaths::MoviesLocation),"movie",ru?"Видео":"Videos");
        pin(standard(QStandardPaths::DownloadLocation),"download",ru?"Загрузки":"Downloads");
        pin(standard(QStandardPaths::MusicLocation),"music_note",ru?"Музыка":"Music");
        pin(standard(QStandardPaths::DesktopLocation),"desktop_windows",ru?"Рабочий стол":"Desktop");
        pin(home+"/Wallpapers","wallpaper",ru?"Обои":"Wallpapers");
        pin("/","hard_drive",ru?"Файловая система":"File system");
        debounce.setSingleShot(true);
        connect(&watcher,&QFileSystemWatcher::directoryChanged,this,[this]{debounce.start(260);});
        connect(&debounce,&QTimer::timeout,this,[this]{browse(dir);});
        auto last=QSettings().value("library/folder",standard(QStandardPaths::PicturesLocation)).toString();
        if (!browse(last)) browse(home);
    }
    QString folder() const { return dir; }
    QVariantList places() const { return locations; }
    QVariantList entries() const { return list; }
    Q_INVOKABLE bool isDirectory(const QString &path) const {
        return QFileInfo(localPath(path)).isDir();
    }
    Q_INVOKABLE bool choose(const QStringList &paths, const QString &start) {
        // Validate explicit selections and drops as a whole before closing.
        // For a click in the grid, only sniff the clicked file, as in Thunar.
        MediaQueue pending;
        for (const auto &name : paths) {
            const auto path = localPath(name);
            const bool requested = start.isEmpty() || start==path;
            if (!pending.add(QFileInfo(path),requested) && requested) return false;
        }
        if (pending.files.isEmpty()) return false;
        pending.current = start.isEmpty() ? pending.files.first() : start;
        if (!pending.detected.contains(pending.current)) return false;
        queue = std::move(pending);
        return true;
    }
    Q_INVOKABLE bool browse(QString path) {
        path=localPath(path);
        if (path.startsWith("~/")) path.replace(0,1,QDir::homePath());
        auto folder=QDir(QDir::cleanPath(path));
        if (path.isEmpty() || !folder.exists() || !folder.isReadable()) return false;
        if (dir!=folder.absolutePath()) {
            if (!watcher.directories().isEmpty()) watcher.removePaths(watcher.directories());
            dir=folder.absolutePath();
            watcher.addPath(dir);
            QSettings().setValue("library/folder",dir);
        }
        list.clear();
        auto files=folder.entryInfoList(QDir::Files|QDir::Dirs|QDir::Readable|QDir::NoDotAndDotDot,QDir::NoSort);
        auto order = fileOrder();
        std::sort(files.begin(), files.end(), [&](const QFileInfo &a, const QFileInfo &b) {
            if (a.isDir()!=b.isDir()) return a.isDir();
            int diff = order.compare(a.fileName(),b.fileName());
            return diff ? diff < 0 : a.fileName() < b.fileName();
        });
        for (const auto &f:files) {
            QString ext=f.suffix().toLower();
            int type=f.isDir()?0:mediaKind(ext);
            if (type<0) continue;
            QString file=f.absoluteFilePath();
            QUrl url;
            if (type==2 || (type==1 && ext=="avif")) {
                auto id=file.toUtf8().toBase64(QByteArray::Base64UrlEncoding);
                url=QUrl("image://tiles/"+QString::number(type)+"/"+id);
            } else if (type==1) url=QUrl::fromLocalFile(file);
            list << QVariantMap{{"path",file},{"name",f.fileName()},{"kind",type},{"preview",url},{"ext",ext.toUpper()}};
        }
        emit changed();
        return true;
    }
signals:
    void changed();
};

// Qt serialises ordinary asynchronous providers on one thread. Keep external
// thumbnail jobs away from the adjacent photo and cancel obsolete work.
class PosterResponse final : public QQuickImageResponse {
    std::atomic_bool cancelled{false};
    QImage image;
public:
    void cancel() override { cancelled = true; }
    void render(const QString &file) {
        if (!cancelled && !file.isEmpty())
            image = VideoPosters({file}).requestImage("0",nullptr,{});
        emit finished();
    }
    QQuickTextureFactory *textureFactory() const override {
        return QQuickTextureFactory::textureFactoryForImage(image);
    }
};

class Posters final : public QQuickAsyncImageProvider {
    const QStringList files;
    QThreadPool pool;
public:
    explicit Posters(const QStringList &paths) : files(paths) { pool.setMaxThreadCount(2); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &) override {
        bool ok;
        int n = id.toInt(&ok);
        auto *response = new PosterResponse;
        const auto file = ok ? files.value(n) : QString();
        pool.start([response,file]{ response->render(file); });
        return response;
    }
};

class Tiles final : public QQuickImageProvider {
public:
    Tiles() : QQuickImageProvider(Image) {}
    QImage requestImage(const QString &id,QSize *size,const QSize &requested) override {
        auto path=QString::fromUtf8(QByteArray::fromBase64(id.section('/',1).toLatin1(),QByteArray::Base64UrlEncoding));
        if (!QDir::isAbsolutePath(path) || !QFileInfo(path).isFile()) return {};
        if (id.startsWith("2/")) return VideoPosters({path}).requestImage("0",size,requested);
        return AvifImages({path}).requestImage("0",size,requested);
    }
};
#include "main.moc"

int main(int argc, char **argv) {
    Player::prepareDecoder();
    QApplication app(argc, argv);
    std::setlocale(LC_NUMERIC,"C");
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
    qmlRegisterType<Player>("Caelestia.Media",1,0,"MediaSurface");
    app.setOrganizationName("caelestia");
    app.setApplicationName("caelestia-photos");
    app.setDesktopFileName("caelestia-photos");
    app.setWindowIcon(QIcon::fromTheme("caelestia-media",QIcon(app.applicationDirPath()+"/caelestia-media.svg")));
    const bool ru = QLocale().language() == QLocale::Russian;
    auto state = qEnvironmentVariable("XDG_STATE_HOME", QDir::homePath() + "/.local/state/asahi-caelestia/current-desktop/state");
    const auto file = state + "/caelestia/scheme.json";
    QQmlApplicationEngine engine;
    auto readTheme = [&] {
        QFile json(file);
        QVariantMap result;
        if (json.open(QFile::ReadOnly)) {
            const auto colors = QJsonDocument::fromJson(json.readAll())["colours"].toObject();
            for(auto it=colors.begin();it!=colors.end();++it) {
                QColor color("#"+it.value().toString());
                if(color.isValid()) result.insert(it.key(),color);
            }
        }
        return result;
    };
    QFileSystemWatcher watcher;
    QTimer refresh;
    refresh.setSingleShot(true);
    refresh.setInterval(140);
    watcher.addPath(QFileInfo(file).absolutePath());
    if (QFileInfo::exists(file)) watcher.addPath(file);
    QObject::connect(&watcher,&QFileSystemWatcher::fileChanged,&refresh,[&]{refresh.start();});
    QObject::connect(&watcher,&QFileSystemWatcher::directoryChanged,&refresh,[&]{refresh.start();});
    QObject::connect(&refresh,&QTimer::timeout,&engine,[&]{
        if (!watcher.files().contains(file) && QFileInfo::exists(file)) watcher.addPath(file);
        const auto colors = readTheme();
        if (colors.contains("surface") && !engine.rootObjects().isEmpty())
            engine.rootObjects().first()->setProperty("scheme",colors);
    });
    MediaQueue queue;
    const auto selection = app.arguments().mid(1);
    if (selection.isEmpty()) {
        Library library(queue,ru);
        engine.addImageProvider("tiles",new Tiles());
        engine.setInitialProperties({{"scheme",readTheme()},{"ru",ru},{"library",QVariant::fromValue(&library)}});
        engine.load(QUrl::fromLocalFile(app.applicationDirPath()+"/Library.qml"));
        if (engine.rootObjects().isEmpty()) return 2;
        auto *window=qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        app.setQuitOnLastWindowClosed(false);
        QEventLoop browse;
        QObject::connect(window,&QWindow::visibleChanged,&browse,[&](bool shown){if(!shown) browse.quit();});
        browse.exec();
        delete window;
        app.setQuitOnLastWindowClosed(true);
        if (queue.files.isEmpty()) return 0;
    } else {
        queue.fromArguments(selection);
        if (queue.files.isEmpty()) return 1;
    }
    const auto &files = queue.files;
    QVariantList photos;
    for (const auto &file : files) {
        const QFileInfo f(file);
        const auto type = queue.detected.value(file);
        QUrl url = type == "avif" ? QUrl("image://avif/" + QString::number(photos.size())) : QUrl::fromLocalFile(file);
        const bool video = videos.contains(type);
        QUrl poster = video ? QUrl("image://poster/"+QString::number(photos.size())) : audio.contains(type) ? QUrl() : url;
        photos << QVariantMap{{"url", url}, {"poster",poster}, {"video",video},{"audio",audio.contains(type)}, {"name", f.fileName()}, {"animated", type == "gif"}};
    }
    engine.addImageProvider("avif", new AvifImages(files));
    engine.addImageProvider("poster",new Posters(files));
    engine.setInitialProperties({{"photos", photos}, {"initial", int(files.indexOf(queue.current))},
                                 {"scheme",readTheme()}, {"ru", ru}});
    engine.load(QUrl::fromLocalFile(app.applicationDirPath() + "/Photos.qml"));
    if (engine.rootObjects().isEmpty()) return 2;
    return app.exec();
}
