#include "library.h"

#include "steam_catalog.h"
#include "vdf.h"

#include <QDateTime>
#include <QCollator>
#include <QCryptographicHash>
#include <QHash>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>

#include <algorithm>
#include <cmath>

#include <sys/stat.h>

using namespace Qt::StringLiterals;

namespace {
QByteArray readFile(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

QJsonDocument readJson(const QString &path)
{
    return QJsonDocument::fromJson(readFile(path));
}

QJsonValue textOrNull(const QString &text)
{
    return text.isEmpty() ? QJsonValue(QJsonValue::Null) : QJsonValue(text);
}

QString existing(const QString &path)
{
    return QFileInfo(path).isFile() ? path : QString();
}

QString firstOf(const QJsonObject &object, std::initializer_list<QLatin1StringView> keys)
{
    for (const auto key : keys) {
        const QString text = object.value(key).toVariant().toString();
        if (!text.isEmpty())
            return text;
    }
    return {};
}

double inGigabytes(double bytes)
{
    return std::round(bytes / (1024.0 * 1024 * 1024) * 100) / 100;
}

struct Game {
    QString source, appId, title, installPath, cover, hero, logo, prefix;
    double bytes = 0;
    double download = 0;
    qint64 lastPlayed = 0;
    qint64 updated = 0;
    int playtimeMinutes = 0;
    QStringList env, launch, depots, systems;
    QJsonArray setup;
    QString tool, system, cloud;
    qint64 cloudSynced = 0;

    QJsonObject json() const
    {
        return {
            {u"id"_s, source + u'-' + appId},
            {u"title"_s, title},
            {u"source"_s, source},
            {u"appId"_s, appId},
            {u"installPath"_s, textOrNull(installPath)},
            {u"cover"_s, textOrNull(cover)},
            {u"hero"_s, textOrNull(hero)},
            {u"logo"_s, textOrNull(logo)},
            {u"sizeGb"_s, inGigabytes(bytes)},
            {u"downloadGb"_s, inGigabytes(download)},
            {u"lastPlayed"_s, lastPlayed},
            {u"updated"_s, updated},
            {u"playtimeMinutes"_s, playtimeMinutes},
            {u"prefix"_s, textOrNull(prefix)},
            {u"env"_s, QJsonArray::fromStringList(env)},
            {u"setup"_s, setup},
            {u"launch"_s, QJsonArray::fromStringList(launch)},
            {u"tool"_s, tool},
            {u"system"_s, system},
            {u"systems"_s, QJsonArray::fromStringList(systems)},
            {u"cloud"_s, cloud},
            {u"cloudSynced"_s, cloudSynced},
        };
    }
};

struct Played {
    qint64 last = 0;
    int minutes = 0;
    QSet<QString> cloud; // One state for each account that has the game.
    qint64 synced = 0;
};

// Manifests often say "LastPlayed 0" for played games; localconfig.vdf is right.
QHash<QString, Played> steamActivity(const QString &steam)
{
    QHash<QString, Played> activity;
    const QDir users(steam + u"/userdata"_s);
    for (const QString &user : users.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const VdfNode apps = parseVdf(readFile(users.filePath(user + u"/config/localconfig.vdf"_s)))
            .at({u"UserLocalConfigStore"_s, u"Software"_s, u"Valve"_s, u"Steam"_s, u"apps"_s});
        for (auto it = apps.children.cbegin(); it != apps.children.cend(); ++it) {
            Played &played = activity[it.key()];
            played.last = std::max(played.last, it->value(u"LastPlayed"_s).toLongLong());
            played.minutes = std::max(played.minutes, it->value(u"Playtime"_s).toInt());
            QString state = it->at({u"cloud"_s}).value(u"last_sync_state"_s);
            if (state == "synchronized"_L1) {
                // Steam also says so of the games that have nothing in the cloud.
                const QString cache = users.filePath(user + u'/' + it.key() + u"/remotecache.vdf"_s);
                if (parseVdf(readFile(cache)).at({it.key()}).children.isEmpty()) {
                    state.clear();
                } else {
                    const qint64 synced = QFileInfo(cache).lastModified().toSecsSinceEpoch();
                    played.synced = played.synced ? std::min(played.synced, synced) : synced;
                }
            }
            played.cloud << state;
        }
    }
    return activity;
}

QString steamArt(const QString &steam, const QString &appId, const QStringList &names)
{
    const QString cache = steam + u"/appcache/librarycache/"_s;
    for (const QString &name : names) {
        QFileInfo newest;
        QDirIterator it(cache + appId, {name}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QFileInfo found = it.nextFileInfo();
            if (!newest.exists() || found.lastModified() > newest.lastModified())
                newest = found;
        }
        if (newest.exists())
            return newest.filePath();
        const QString flat = existing(cache + appId + u'_' + name);
        if (!flat.isEmpty())
            return flat;
    }
    return {};
}

QStringList steamRoots(const QString &steam)
{
    QStringList roots;
    const VdfNode folders = parseVdf(readFile(steam + u"/steamapps/libraryfolders.vdf"_s)).at({u"libraryfolders"_s});
    for (const VdfNode &folder : folders.children)
        roots << folder.value(u"path"_s);
    roots << steam;
    roots.removeAll(QString());
    roots.removeDuplicates();
    return roots;
}

void addSteamArt(Game &game, const QString &steam)
{
    game.cover = steamArt(steam, game.appId, {u"library_600x900.jpg"_s, u"library_capsule.jpg"_s});
    game.hero = steamArt(steam, game.appId, {u"library_hero.jpg"_s});
    game.logo = steamArt(steam, game.appId, {u"logo.png"_s});
}

// Bit 4 means fully installed, and stays set while an update is waiting.
bool isInstalled(const VdfNode &manifest)
{
    return manifest.value(u"StateFlags"_s).toInt() & 4;
}

QList<Game> scanSteam(const LibraryPaths &paths)
{
    const QString steam = paths.steam();
    if (!QFileInfo(steam).isDir())
        return {};

    const QStringList roots = steamRoots(steam);
    const auto activity = steamActivity(steam);
    QSet<QString> seen;
    QList<Game> games;
    for (const QString &root : roots) {
        const QDir apps(root + u"/steamapps"_s);
        for (const QString &manifest : apps.entryList({u"appmanifest_*.acf"_s}, QDir::Files)) {
            const VdfNode state = parseVdf(readFile(apps.filePath(manifest))).at({u"AppState"_s});
            Game game;
            game.source = u"steam"_s;
            game.appId = state.value(u"appid"_s);
            game.title = state.value(u"name"_s);
            const QString folder = state.value(u"installdir"_s);
            if (game.appId.isEmpty() || game.title.isEmpty() || folder.isEmpty() || !isInstalled(state))
                continue;

            // Proton and the runtimes ship a toolmanifest.vdf; the redistributables, Proton's voice files
            // and its anti-cheat runtimes don't.
            static const QSet<QString> tools{u"228980"_s, u"3086180"_s, u"1161040"_s, u"1826330"_s};
            game.installPath = apps.filePath(u"common/"_s + folder);
            if (tools.contains(game.appId) || QFileInfo::exists(game.installPath + u"/toolmanifest.vdf"_s))
                continue;
            if (seen.contains(game.appId))
                continue;
            seen.insert(game.appId);

            const Played played = activity.value(game.appId);
            game.lastPlayed = std::max(played.last, state.value(u"LastPlayed"_s).toLongLong());
            game.updated = state.value(u"LastUpdated"_s).toLongLong();
            game.playtimeMinutes = played.minutes;
            if (played.cloud.size() == 1)
                game.cloud = *played.cloud.cbegin();
            game.cloudSynced = played.synced;
            game.bytes = state.value(u"SizeOnDisk"_s).toDouble();
            addSteamArt(game, steam);
            game.launch = {u"steam"_s, u"-applaunch"_s, game.appId};
            game.depots = state.at({u"InstalledDepots"_s}).children.keys();
            games << game;
        }
    }
    return games;
}

QList<Game> scanSteamAvailable(const LibraryPaths &paths)
{
    const QString steam = paths.steam();
    QSet<quint32> apps = steamPackageApps(steam);
    for (const QString &root : steamRoots(steam)) {
        const QDir folder(root + u"/steamapps"_s);
        for (const QString &manifest : folder.entryList({u"appmanifest_*.acf"_s}, QDir::Files)) {
            const VdfNode state = parseVdf(readFile(folder.filePath(manifest))).at({u"AppState"_s});
            if (isInstalled(state))
                apps.remove(state.value(u"appid"_s).toUInt());
        }
    }

    const auto found = steamGames(steam, apps);
    const auto activity = steamActivity(steam);
    QList<Game> games;
    for (auto it = found.cbegin(); it != found.cend(); ++it) {
        Game game;
        game.source = u"steam"_s;
        game.appId = QString::number(it.key());
        game.title = it->title;
        game.bytes = double(it->size);
        game.download = double(it->download);
        const Played played = activity.value(game.appId);
        game.lastPlayed = played.last;
        game.playtimeMinutes = played.minutes;
        addSteamArt(game, steam);
        games << game;
    }
    return games;
}

// What the user, here or in Steam, chose to run each game with.
QHash<QString, QString> steamChosenTools(const QString &steam)
{
    const VdfNode mapping = parseVdf(readFile(steam + u"/config/config.vdf"_s))
        .at({u"InstallConfigStore"_s, u"Software"_s, u"Valve"_s, u"Steam"_s, u"CompatToolMapping"_s});
    QHash<QString, QString> chosen;
    for (auto it = mapping.children.cbegin(); it != mapping.children.cend(); ++it) {
        if (it.key() != "0"_L1 && !it->value(u"name"_s).isEmpty())
            chosen.insert(it.key(), it->value(u"name"_s));
    }
    return chosen;
}

QList<SteamTool> steamCustomTools(const QString &steam)
{
    QList<SteamTool> tools;
    for (const QString &place : {steam + u"/compatibilitytools.d"_s, u"/usr/share/steam/compatibilitytools.d"_s}) {
        const QDir folder(place);
        for (const QString &name : folder.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const VdfNode list = parseVdf(readFile(folder.filePath(name + u"/compatibilitytool.vdf"_s)))
                .at({u"compatibilitytools"_s, u"compat_tools"_s});
            for (auto it = list.children.cbegin(); it != list.children.cend(); ++it) {
                const QString title = it->value(u"display_name"_s);
                tools << SteamTool{it.key(), title.isEmpty() ? it.key() : title, {},
                                   it->value(u"from_oslist"_s) == "windows"_L1, {}};
            }
        }
    }
    return tools;
}

// Fills in how each game runs, and returns the versions of Proton that are ready to use.
QJsonArray addSteamTools(const LibraryPaths &paths, QList<Game> &games)
{
    const QString steam = paths.steam();
    QSet<quint32> wanted;
    for (const Game &game : std::as_const(games))
        wanted << game.appId.toUInt();
    QList<SteamTool> tools;
    const auto catalog = steamGames(steam, wanted, &tools);
    tools += steamCustomTools(steam);

    const auto chosen = steamChosenTools(steam);
    QSet<QString> inUse;
    for (Game &game : games) {
        const SteamGame known = catalog.value(game.appId.toUInt());
        game.systems = known.systems;
        // Without the game in the catalogue there is no way to know.
        game.cloud = known.title.isEmpty() ? QString()
            : !known.usesCloud ? u"none"_s
            : game.cloud == "synchronized"_L1 ? u"synced"_s
            : game.cloud == "changesincloud"_L1 ? u"changes"_s : u"used"_s;
        for (const QString &depot : std::as_const(game.depots)) {
            if (known.depots.contains(depot))
                game.system = known.depots.value(depot);
        }
        if (game.system.isEmpty() && known.systems.contains(u"linux"_s) != known.systems.contains(u"windows"_s))
            game.system = known.systems.contains(u"linux"_s) ? u"linux"_s : u"windows"_s;
        game.tool = chosen.value(game.appId);
        for (const SteamTool &tool : std::as_const(tools)) {
            const QString name = game.tool.toLower();
            if (name.isEmpty() || (tool.name.toLower() != name && !tool.aliases.contains(name)))
                continue;
            game.tool = tool.runsWindows ? tool.name : u"native"_s;
            break;
        }
        inUse << game.tool;
    }

    const auto installed = [roots = steamRoots(steam)](const QString &app) {
        return std::any_of(roots.cbegin(), roots.cend(), [&app](const QString &root) {
            return isInstalled(parseVdf(readFile(root + u"/steamapps/appmanifest_"_s + app + u".acf"_s)).at({u"AppState"_s}));
        });
    };
    std::sort(tools.begin(), tools.end(), [](const SteamTool &a, const SteamTool &b) {
        static const QCollator order = [] {
            // Without a language, the system's order can't tell that 11 goes after 9.
            QCollator collator{QLocale(QLocale::English)};
            collator.setNumericMode(true);
            return collator;
        }();
        return order.compare(a.title, b.title) > 0;
    });
    QJsonArray usable;
    for (const SteamTool &tool : std::as_const(tools)) {
        if (tool.runsWindows && (tool.appId.isEmpty() || inUse.contains(tool.name) || installed(tool.appId)))
            usable << QJsonObject{{u"name"_s, tool.name}, {u"title"_s, tool.title}};
    }
    return usable;
}

// "index" is the number that Steam's own commands use for the folder.
QJsonArray steamFolders(const QString &steam)
{
    const VdfNode folders = parseVdf(readFile(steam + u"/steamapps/libraryfolders.vdf"_s)).at({u"libraryfolders"_s});
    QMap<int, QJsonObject> found;
    for (auto it = folders.children.cbegin(); it != folders.children.cend(); ++it) {
        const QString path = it->value(u"path"_s);
        bool numbered = false;
        const int index = it.key().toInt(&numbered);
        if (!numbered || !QFileInfo(path + u"/steamapps"_s).isDir())
            continue;
        const QStorageInfo disk(path);
        QString name = it->value(u"label"_s);
        const bool main = QFileInfo(path).canonicalFilePath() == QFileInfo(steam).canonicalFilePath();
        if (name.isEmpty() && !main)
            name = QFileInfo(disk.isRoot() ? path : disk.rootPath()).fileName();
        found.insert(index, {{u"index"_s, index}, {u"path"_s, path}, {u"name"_s, name},
                             {u"disk"_s, name}, {u"device"_s, QString::fromUtf8(disk.device())},
                             {u"freeGb"_s, inGigabytes(double(disk.bytesAvailable()))},
                             {u"usedGb"_s, inGigabytes(double(disk.bytesTotal() - disk.bytesFree()))},
                             {u"totalGb"_s, inGigabytes(double(disk.bytesTotal()))}});
    }
    QStringList names;
    for (const QJsonObject &folder : std::as_const(found))
        names << folder.value("name"_L1).toString();
    QJsonArray list;
    for (QJsonObject folder : std::as_const(found)) {
        const QString name = folder.value("name"_L1).toString();
        if (!name.isEmpty() && names.count(name) > 1)
            folder.insert("name"_L1, name + u" · "_s + QFileInfo(folder.value("path"_L1).toString()).fileName());
        list << folder;
    }
    return list;
}

bool isSteamRunning(const LibraryPaths &paths)
{
    const QString pid = QString::fromLatin1(readFile(paths.home + u"/.steam/steam.pid"_s)).trimmed();
    return !pid.isEmpty() && readFile(u"/proc/"_s + pid + u"/comm"_s).trimmed() == "steam";
}

struct SteamSchedule {
    QHash<QString, QString> states;
    QHash<QString, QString> times;
    QHash<QString, int> turns; // The last one put first has the highest.
    bool stopped = false;
};

SteamSchedule steamSchedule(const QString &steam)
{
    QFile log(steam + u"/logs/content_log.txt"_s);
    if (!log.open(QIODevice::ReadOnly))
        return {};
    log.seek(std::max(0LL, log.size() - 512 * 1024));
    static const QRegularExpression line(
        u"(?:\\[([^\\]]*)\\] )?AppID (\\d+) (?:state changed : (.*)|(scheduler update : Priority First)|(update canceled : Disabled))"_s);
    SteamSchedule schedule;
    auto matches = line.globalMatch(QString::fromUtf8(log.readAll()));
    while (matches.hasNext()) {
        const auto match = matches.next();
        const QString app = match.captured(2);
        if (match.hasCaptured(5)) {
            schedule.stopped = true;
        } else if (match.hasCaptured(4)) {
            schedule.turns.insert(app, int(match.capturedStart()));
        } else {
            schedule.states.insert(app, match.captured(3));
            schedule.times.insert(app, match.captured(1));
            if (match.captured(3).contains("Update Running"_L1))
                schedule.stopped = false;
        }
    }
    return schedule;
}

// Steam only updates the manifest now and then, so the files themselves tell the progress.
double bytesOnDisk(const QString &folder)
{
    double bytes = 0;
    QDirIterator files(folder, QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories);
    while (files.hasNext()) {
        struct stat file;
        if (lstat(QFile::encodeName(files.next()).constData(), &file) == 0)
            bytes += double(file.st_blocks) * 512;
    }
    return bytes;
}

QString heroicTool(const LibraryPaths &paths, const QString &name)
{
    const QString bundled = existing(paths.heroicBin + u'/' + name);
    return bundled.isEmpty() ? QStandardPaths::findExecutable(name) : bundled;
}

QString heroicIcon(const LibraryPaths &paths, const QString &id)
{
    return existing(paths.heroic() + u"/icons/"_s + id + u".jpg"_s);
}

// Heroic names cached images after the SHA-256 of their URL, query included.
QString heroicImage(const LibraryPaths &paths, const QString &url)
{
    if (url.isEmpty())
        return {};
    for (const QString &size : {u""_s, u"?h=800&resize=1&w=600"_s, u"?h=400&resize=1&w=300"_s}) {
        const QByteArray name = QCryptographicHash::hash((url + size).toUtf8(), QCryptographicHash::Sha256).toHex();
        const QString image = existing(paths.heroic() + u"/images-cache/"_s + QString::fromLatin1(name));
        if (!image.isEmpty())
            return image;
    }
    return {};
}

double sizeInBytes(const QJsonValue &value)
{
    if (value.isDouble())
        return value.toDouble();
    const QStringList parts = value.toString().split(u' ', Qt::SkipEmptyParts);
    double bytes = parts.isEmpty() ? 0 : parts[0].toDouble();
    if (parts.size() > 1) {
        const auto power = u"BKMGT"_s.indexOf(parts[1][0].toUpper());
        bytes *= std::pow(1024.0, std::max<qsizetype>(0, power));
    }
    return bytes;
}

void addHeroicActivity(Game &game, const QJsonObject &activity)
{
    const QJsonObject played = activity.value(game.appId).toObject();
    game.playtimeMinutes = int(played.value("totalPlayed"_L1).toDouble());
    game.lastPlayed = QDateTime::fromString(played.value("lastPlayed"_L1).toString(), Qt::ISODate).toSecsSinceEpoch();
    game.lastPlayed = std::max<qint64>(0, game.lastPlayed);
    const QFileInfo folder(game.installPath);
    if (folder.exists())
        game.updated = folder.lastModified().toSecsSinceEpoch();
}

QJsonObject heroicActivity(const LibraryPaths &paths)
{
    return readJson(paths.heroic() + u"/store/timestamp.json"_s).object();
}

QString quoted(const QString &text)
{
    return u'\'' + QString(text).replace(u"'"_s, u"'\"'\"'"_s) + u'\'';
}

QString steamRuntime(const LibraryPaths &paths, const QString &protonFolder)
{
    const QString id = parseVdf(readFile(protonFolder + u"/toolmanifest.vdf"_s))
        .at({u"manifest"_s}).value(u"require_tool_appid"_s);
    if (id.isEmpty())
        return {};
    const VdfNode folders = parseVdf(readFile(paths.steam() + u"/steamapps/libraryfolders.vdf"_s)).at({u"libraryfolders"_s});
    QStringList roots{paths.steam()};
    for (const VdfNode &folder : folders.children)
        roots << folder.value(u"path"_s);
    for (const QString &root : std::as_const(roots)) {
        const VdfNode state = parseVdf(readFile(root + u"/steamapps/appmanifest_"_s + id + u".acf"_s)).at({u"AppState"_s});
        const QString entry = root + u"/steamapps/common/"_s + state.value(u"installdir"_s) + u"/_v2-entry-point"_s;
        if (state.value(u"StateFlags"_s).toInt() & 4 && QFileInfo(entry).isFile())
            return entry;
    }
    return {};
}

QStringList heroicWine(const LibraryPaths &paths, Game &game, const QString &store, QStringList *proton = nullptr)
{
    const QJsonObject settings = readJson(paths.heroic() + u"/GamesConfig/"_s + game.appId + u".json"_s)
        .object().value(game.appId).toObject();
    const QJsonObject version = settings.value("wineVersion"_L1).toObject();
    const QString wine = version.value("bin"_L1).toString();
    game.prefix = settings.value("winePrefix"_L1).toString();

    for (const QJsonValue &option : settings.value("enviromentOptions"_L1).toArray())
        game.env << option["key"_L1].toString() + u'=' + option["value"_L1].toString();
    QStringList wrapper;
    for (const QJsonValue &option : settings.value("wrapperOptions"_L1).toArray()) {
        if (option["exe"_L1].toString().isEmpty())
            continue;
        wrapper << quoted(option["exe"_L1].toString());
        for (const QString &argument : QProcess::splitCommand(option["args"_L1].toString()))
            wrapper << quoted(argument);
    }

    QStringList arguments;
    if (version.value("type"_L1).toString() == "proton"_L1 && !wine.isEmpty() && !game.prefix.isEmpty()) {
        // Proton's script prepares the prefix; calling its Wine directly skips that.
        game.env << u"STEAM_COMPAT_DATA_PATH="_s + game.prefix
                 << u"STEAM_COMPAT_CLIENT_INSTALL_PATH="_s + paths.steam()
                 << u"STEAM_COMPAT_INSTALL_PATH="_s + game.installPath
                 << u"WINEPREFIX="_s + game.prefix + u"/pfx"_s
                 << u"UMU_ID=umu-0"_s << u"STORE="_s + store;
        if (!settings.value("enableEsync"_L1).toBool(true))
            game.env << u"PROTON_NO_ESYNC=1"_s;
        if (!settings.value("enableFsync"_L1).toBool(true))
            game.env << u"PROTON_NO_FSYNC=1"_s;
        QStringList command{wine, u"waitforexitandrun"_s};
        const QString runtime = steamRuntime(paths, QFileInfo(wine).path());
        if (!runtime.isEmpty())
            command = QStringList{runtime, u"--verb=waitforexitandrun"_s, u"--"_s} + command;
        for (const QString &part : std::as_const(command))
            wrapper << quoted(part);
        if (proton)
            *proton = command;
        arguments << u"--no-wine"_s;
    } else {
        if (!wine.isEmpty())
            arguments << u"--wine"_s << wine;
        if (!game.prefix.isEmpty())
            arguments << u"--wine-prefix"_s << game.prefix;
    }
    if (!wrapper.isEmpty())
        arguments << u"--wrapper"_s << wrapper.join(u' ');
    return arguments;
}

QString correctedExecutable(const QString &folder, const QString &executable)
{
    if (folder.isEmpty() || executable.isEmpty() || QFileInfo(folder + u'/' + executable).isFile())
        return {};
    const QString wanted = QFileInfo(executable).fileName();
    for (const QFileInfo &entry : QDir(folder).entryInfoList(QDir::Files)) {
        if (entry.fileName().compare(wanted, Qt::CaseInsensitive) == 0)
            return entry.filePath();
    }
    return {};
}

QJsonArray installedList(const QString &path)
{
    const QJsonDocument document = readJson(path);
    return document.isArray() ? document.array() : document.object().value("installed"_L1).toArray();
}

QList<Game> scanEpic(const LibraryPaths &paths)
{
    const QString config = paths.heroic() + u"/legendaryConfig/legendary"_s;
    const QString legendary = heroicTool(paths, u"legendary"_s);
    if (legendary.isEmpty())
        return {};
    const QJsonObject installed = readJson(config + u"/installed.json"_s).object();
    const QJsonObject activity = heroicActivity(paths);
    QList<Game> games;
    for (auto it = installed.begin(); it != installed.end(); ++it) {
        const QJsonObject info = it.value().toObject();
        if (info.value("is_dlc"_L1).toBool())
            continue;
        Game game;
        game.source = u"epic"_s;
        game.appId = it.key();
        game.title = info.value("title"_L1).toString(it.key());
        game.installPath = info.value("install_path"_L1).toString();
        game.cover = heroicIcon(paths, game.appId);
        const QJsonArray images = readJson(config + u"/metadata/"_s + game.appId + u".json"_s)
            .object().value("metadata"_L1).toObject().value("keyImages"_L1).toArray();
        for (const QJsonValue &image : images) {
            const QString type = image["type"_L1].toString();
            QString *slot = type == "DieselGameBoxTall"_L1 ? &game.cover
                : type == "DieselGameBox"_L1               ? &game.hero
                : type == "DieselGameBoxLogo"_L1           ? &game.logo
                                                           : nullptr;
            if (slot && slot->isEmpty())
                *slot = heroicImage(paths, image["url"_L1].toString());
        }
        game.bytes = sizeInBytes(info.value("install_size"_L1));
        addHeroicActivity(game, activity);
        game.env = {u"LEGENDARY_CONFIG_PATH="_s + config};
        game.launch = {legendary, u"launch"_s, game.appId, u"--skip-version-check"_s};
        const QString exe = correctedExecutable(game.installPath, info.value("executable"_L1).toString());
        if (!exe.isEmpty())
            game.launch << u"--override-exe"_s << exe;
        game.launch << heroicWine(paths, game, u"egs"_s);
        games << game;
    }
    return games;
}

QJsonArray gogSetup(const LibraryPaths &paths, const Game &game, const QJsonObject &installed, const QStringList &proton)
{
    const QJsonObject manifest = readJson(paths.heroic() + u"/gogdlConfig/heroic_gogdl/manifests/"_s + game.appId).object();
    const QString redist = paths.heroic() + u"/tools/redist/gog/"_s;
    QJsonArray setup;

    const QString interpreter = existing(redist + u"__redist/ISI/scriptinterpreter.exe"_s);
    if (manifest.value("scriptInterpreter"_L1).toBool() && !interpreter.isEmpty()) {
        const auto windowsPath = [](const QString &path) { return u"Z:"_s + QString(path).replace(u'/', u'\\'); };
        const QString code = installed.value("language"_L1).toString(u"en-US"_s);
        const QString language = QLocale::languageToString(QLocale(code).language());
        setup << QJsonArray::fromStringList(proton + QStringList{
            interpreter, u"/VERYSILENT"_s, u"/DIR="_s + windowsPath(game.installPath),
            u"/Language="_s + language, u"/LANG="_s + language, u"/ProductId="_s + game.appId, u"/galaxyclient"_s,
            u"/buildId="_s + installed.value("buildId"_L1).toString(),
            u"/versionName="_s + installed.value("version"_L1).toString(), u"/lang-code="_s + code,
            u"/supportDir="_s + windowsPath(paths.heroic() + u"/gogdlConfig/heroic_gogdl/gog-support/"_s + game.appId),
            // The typo is in GOG's script, so both spellings are needed.
            u"/nodesktopshorctut"_s, u"/nodesktopshortcut"_s});
    }

    QStringList wanted;
    for (const QJsonValue &dependency : manifest.value("dependencies"_L1).toArray())
        wanted << dependency.toString();
    for (const QJsonValue &depot : manifest.value("product"_L1).toObject().value("depots"_L1).toArray())
        wanted << depot["redist"_L1].toString();
    wanted.removeDuplicates();
    if (wanted.isEmpty())
        return setup;
    for (const QJsonValue &depot : readJson(redist + u".gogdl-redist-manifest"_s).object().value("depots"_L1).toArray()) {
        const QString path = depot["executable"_L1]["path"_L1].toString();
        if (!wanted.contains(depot["dependencyId"_L1].toString()) || !path.startsWith("__redist/"_L1)
            || existing(redist + path).isEmpty())
            continue;
        QStringList command = proton;
        if (path.endsWith(".msi"_L1, Qt::CaseInsensitive))
            command << u"msiexec"_s << u"/i"_s;
        command << redist + path << QProcess::splitCommand(depot["executable"_L1]["arguments"_L1].toString());
        setup << QJsonArray::fromStringList(command);
    }
    return setup;
}

QList<Game> scanGog(const LibraryPaths &paths)
{
    const QString store = paths.heroic() + u"/gog_store"_s;
    const QString auth = existing(store + u"/auth.json"_s);
    const QString gogdl = heroicTool(paths, u"gogdl"_s);
    if (gogdl.isEmpty() || auth.isEmpty())
        return {};
    const QJsonObject activity = heroicActivity(paths);
    QHash<QString, QJsonObject> library;
    for (const QJsonValue &value : readJson(paths.heroic() + u"/store_cache/gog_library.json"_s).object().value("games"_L1).toArray())
        library.insert(value["app_name"_L1].toString(), value.toObject());
    QList<Game> games;
    for (const QJsonValue &value : installedList(store + u"/installed.json"_s)) {
        const QJsonObject info = value.toObject();
        if (info.value("is_dlc"_L1).toBool())
            continue;
        Game game;
        game.source = u"gog"_s;
        game.appId = firstOf(info, {"id"_L1, "appName"_L1});
        if (game.appId.isEmpty())
            continue;
        const QJsonObject known = library.value(game.appId);
        game.installPath = firstOf(info, {"install_path"_L1, "path"_L1});
        game.title = firstOf(known, {"title"_L1});
        if (game.title.isEmpty())
            game.title = firstOf(info, {"title"_L1, "name"_L1});
        if (game.title.isEmpty())
            game.title = QFileInfo(game.installPath).fileName();
        if (game.title.isEmpty())
            game.title = game.appId;
        game.cover = heroicImage(paths, known.value("art_square"_L1).toString());
        if (game.cover.isEmpty())
            game.cover = heroicIcon(paths, game.appId);
        game.hero = heroicImage(paths, known.value("art_background"_L1).toString());
        if (game.hero.isEmpty())
            game.hero = heroicImage(paths, known.value("art_cover"_L1).toString());
        game.logo = heroicImage(paths, known.value("art_logo"_L1).toString());
        game.bytes = sizeInBytes(info.value("install_size"_L1));
        addHeroicActivity(game, activity);
        game.env = {u"GOGDL_CONFIG_PATH="_s + store};
        game.launch = {gogdl, u"--auth-config-path"_s, auth, u"launch"_s, u"--platform"_s};
        // Heroic keeps a Wine choice for native games too.
        if (info.value("platform"_L1).toString() == "linux"_L1) {
            game.launch << u"linux"_s;
        } else {
            QStringList proton;
            game.launch << u"windows"_s << heroicWine(paths, game, u"gog"_s, &proton);
            if (!proton.isEmpty())
                game.setup = gogSetup(paths, game, info, proton);
        }
        game.launch << game.installPath << game.appId;
        games << game;
    }
    return games;
}

QJsonArray amazonSetup(const Game &game, const QStringList &proton)
{
    QJsonArray setup;
    for (const QJsonValue &step : readJson(game.installPath + u"/fuel.json"_s).object().value("PostInstall"_L1).toArray()) {
        const QString program = existing(game.installPath + u'/' + step["Command"_L1].toString().replace(u'\\', u'/'));
        if (program.isEmpty())
            continue;
        QStringList command = proton + QStringList{program};
        for (const QJsonValue &argument : step["Args"_L1].toArray())
            command << argument.toString();
        setup << QJsonArray::fromStringList(command);
    }
    return setup;
}

QList<Game> scanAmazon(const LibraryPaths &paths)
{
    const QString config = paths.heroic() + u"/nile_config"_s;
    const QString nile = heroicTool(paths, u"nile"_s);
    if (nile.isEmpty())
        return {};
    const QJsonObject activity = heroicActivity(paths);
    QHash<QString, QJsonObject> library;
    for (const QJsonValue &value : readJson(paths.heroic() + u"/store_cache/nile_library.json"_s).object().value("library"_L1).toArray())
        library.insert(value["app_name"_L1].toString(), value.toObject());
    QList<Game> games;
    for (const QJsonValue &value : readJson(config + u"/nile/installed.json"_s).array()) {
        Game game;
        game.source = u"amazon"_s;
        game.appId = value["id"_L1].toString();
        game.installPath = value["path"_L1].toString();
        if (game.appId.isEmpty() || game.installPath.isEmpty())
            continue;
        const QJsonObject known = library.value(game.appId);
        game.title = known.value("title"_L1).toString();
        if (game.title.isEmpty())
            game.title = QFileInfo(game.installPath).fileName();
        game.cover = heroicImage(paths, known.value("art_square"_L1).toString());
        if (game.cover.isEmpty())
            game.cover = heroicIcon(paths, game.appId);
        game.hero = heroicImage(paths, known.value("art_background"_L1).toString());
        if (game.hero.isEmpty())
            game.hero = heroicImage(paths, known.value("art_cover"_L1).toString());
        game.logo = heroicImage(paths, known.value("art_logo"_L1).toString());
        game.bytes = sizeInBytes(value["size"_L1]);
        addHeroicActivity(game, activity);
        game.env = {u"NILE_CONFIG_PATH="_s + config};
        QStringList proton;
        game.launch = QStringList{nile, u"launch"_s} + heroicWine(paths, game, u"amazon"_s, &proton) + QStringList{game.appId};
        if (!proton.isEmpty())
            game.setup = amazonSetup(game, proton);
        games << game;
    }
    return games;
}

QJsonArray toJson(const LibraryPaths &paths, QList<Game> &games)
{
    for (Game &game : games) {
        const QString folder = paths.art(game.source + u'-' + game.appId);
        for (const auto &[name, slot] : {std::pair(u"/cover"_s, &game.cover), {u"/hero"_s, &game.hero}, {u"/logo"_s, &game.logo}}) {
            const QString image = existing(folder + name);
            if (!image.isEmpty())
                *slot = image;
        }
    }

    std::sort(games.begin(), games.end(), [](const Game &a, const Game &b) {
        const int order = a.title.compare(b.title, Qt::CaseInsensitive);
        return order != 0 ? order < 0 : a.appId < b.appId;
    });

    QJsonArray list;
    for (const Game &game : std::as_const(games))
        list << game.json();
    return list;
}

}

QStringList allSources()
{
    return {u"steam"_s, u"epic"_s, u"gog"_s, u"amazon"_s};
}

QStringList enabledSources(const LibraryPaths &paths)
{
    const QJsonObject chosen = readJson(paths.settings()).object().value("sources"_L1).toObject();
    QStringList enabled;
    for (const QString &source : allSources()) {
        if (chosen.value(source).toBool(true))
            enabled << source;
    }
    return enabled;
}

QJsonObject scanLibrary(const LibraryPaths &paths, const QStringList &sources)
{
    QList<Game> games;
    QJsonArray tools;
    if (sources.contains("steam"_L1)) {
        games += scanSteam(paths);
        tools = addSteamTools(paths, games);
    }
    if (sources.contains("epic"_L1))
        games += scanEpic(paths);
    if (sources.contains("gog"_L1))
        games += scanGog(paths);
    if (sources.contains("amazon"_L1))
        games += scanAmazon(paths);

    QJsonObject enabled;
    for (const QString &source : allSources())
        enabled.insert(source, sources.contains(source));
    return {{u"games"_s, toJson(paths, games)}, {u"sources"_s, enabled}, {u"tools"_s, tools}};
}

QJsonObject scanAvailable(const LibraryPaths &paths)
{
    QList<Game> games = scanSteamAvailable(paths);
    return {{u"games"_s, toJson(paths, games)}, {u"folders"_s, steamFolders(paths.steam())}};
}

QJsonObject scanDownloads(const LibraryPaths &paths)
{
    const QString steam = paths.steam();
    const bool running = isSteamRunning(paths);
    const SteamSchedule schedule = steamSchedule(steam);
    const QString opened = QFileInfo(paths.home + u"/.steam/steam.pid"_s).lastModified().toString(u"yyyy-MM-dd hh:mm:ss"_s);
    // Written by omachine-steam: what the user wants while the rest is paused.
    const QFileInfo marker(paths.runtime + u"/omachine-steam-stopped"_s);
    const bool marked = running && marker.exists()
        && marker.lastModified() >= QFileInfo(paths.home + u"/.steam/steam.pid"_s).lastModified();
    const bool stopped = marked || schedule.stopped;
    const QStringList wanted = marked ? QString::fromLatin1(readFile(marker.filePath())).split(u'\n') : QStringList();
    QHash<QString, QJsonObject> folders;
    for (const QJsonValue &folder : steamFolders(steam))
        folders.insert(folder["path"_L1].toString(), folder.toObject());
    QJsonArray downloads;
    QJsonArray installed;
    QJsonObject updating;
    for (const QString &root : steamRoots(steam)) {
        const QDir folder(root + u"/steamapps"_s);
        for (const QString &manifest : folder.entryList({u"appmanifest_*.acf"_s}, QDir::Files)) {
            const VdfNode state = parseVdf(readFile(folder.filePath(manifest))).at({u"AppState"_s});
            const QString app = state.value(u"appid"_s);
            if (app.isEmpty())
                continue;
            const bool ready = isInstalled(state);
            const QString files = folder.filePath(u"downloading/"_s + app);
            const double staged = state.value(u"BytesStaged"_s).toDouble();
            double total = state.value(u"BytesToStage"_s).toDouble();
            // Until an update starts, the manifest keeps the sizes of the previous one.
            if (ready && staged >= total && !QFileInfo::exists(files))
                total = 0;
            const auto done = [&] { return std::min(total, std::max(staged, bytesOnDisk(files))); };
            const int index = folders.value(root).value("index"_L1).toInt();
            const QString now = running ? schedule.states.value(app) : QString();
            const bool outdated = state.value(u"StateFlags"_s).toInt() & 2 || now.contains("Update Required"_L1);
            if (outdated)
                updating.insert(u"steam-"_s + app, QJsonObject{{u"folder"_s, index}, {u"done"_s, done()}, {u"total"_s, total}});
            if (ready)
                installed << u"steam-"_s + app;
            // Shaders and the like only wait in the queue of the Steam that is open, not in the manifest.
            const bool queued = now.contains("Update Queued"_L1) && schedule.times.value(app) >= opened;
            if (ready && !outdated && !queued)
                continue;
            const bool active = now.contains("Update Running"_L1);
            const bool paused = state.value(u"StateFlags"_s).toInt() & 512 || (stopped && !wanted.contains(app));
            downloads << QJsonObject{{u"id"_s, u"steam-"_s + app},
                                     {u"state"_s, active ? u"active"_s : paused ? u"paused"_s : u"waiting"_s},
                                     {u"update"_s, ready},
                                     {u"turn"_s, schedule.turns.value(app)},
                                     {u"folder"_s, index},
                                     {u"done"_s, done()},
                                     {u"total"_s, total}};
        }
    }
    QJsonObject chosen;
    const auto tools = steamChosenTools(steam);
    for (auto it = tools.cbegin(); it != tools.cend(); ++it)
        chosen.insert(u"steam-"_s + it.key(), it.value());
    return {{u"downloads"_s, downloads}, {u"installed"_s, installed}, {u"stopped"_s, stopped},
            {u"updating"_s, updating}, {u"tools"_s, chosen}};
}
