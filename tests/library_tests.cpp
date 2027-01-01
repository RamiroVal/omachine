#include "library.h"
#include "vdf.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QProcess>
#include <QTemporaryDir>
#include <QTest>

#include <sys/prctl.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace {
QByteArray number(quint64 value, int bytes = 4)
{
    QByteArray out;
    for (int i = 0; i < bytes; ++i)
        out += char(value >> (8 * i));
    return out;
}

// Binary VDF. With "strings", names are positions in that table.
struct Binary {
    QByteArrayList *strings = nullptr;

    QByteArray key(const QByteArray &name) const
    {
        if (!strings)
            return name + '\0';
        if (!strings->contains(name))
            *strings << name;
        return number(quint64(strings->indexOf(name)));
    }
    QByteArray text(const QByteArray &name, const QByteArray &value) const { return '\1' + key(name) + value + '\0'; }
    QByteArray integer(const QByteArray &name, quint32 value) const { return '\2' + key(name) + number(value); }
    QByteArray object(const QByteArray &name, const QByteArray &content) const { return '\0' + key(name) + content + '\x08'; }
    QByteArray depot(const QByteArray &id, const QByteArray &size, const QByteArray &config, const QByteArray &other = {}) const
    {
        return object(id, object("config", config) + other
                              + object("manifests", object("public", text("size", size) + text("download", size + "0"))));
    }
    QByteArray tools() const
    {
        const auto tool = [this](const QByteArray &name, const QByteArray &title, quint32 app, const QByteArray &from, const QByteArray &aliases) {
            return object(name, integer("appid", app) + text("display_name", title) + text("from_oslist", from) + text("aliases", aliases));
        };
        return tool("proton_9", "Proton 9.0", 109, "windows", "proton-9") + tool("proton_11", "Proton 11.0", 111, "windows", "proton-stable,proton-11")
            + tool("proton_8", "Proton 8.0", 108, "windows", "") + tool("steamlinuxruntime", "Runtime", 101, "linux", "native,scout");
    }
    QByteArray app(quint32 id, const QByteArray &title, const QByteArray &type, const QByteArray &systems, bool cloud) const
    {
        const QByteArray depots = depot("1", "1073741824", {}) + depot("2", "2147483648", text("oslist", "windows"))
            + depot("3", "4294967296", text("oslist", "linux") + text("osarch", "64")) + depot("4", "8589934592", text("osarch", "32"))
            + depot("5", "17179869184", text("language", "french")) + depot("6", "34359738368", {}, text("dlcappid", "9"))
            + depot("7", "68719476736", {}, text("depotfromapp", "9")) + depot("8", "-5", {}) + text("branches", "x");
        return object("appinfo", integer("appid", id) + object("depots", depots)
                          + object("common", text("name", title) + text("type", type) + text("oslist", systems))
                          + (cloud ? object("ufs", integer("quota", 1000)) : QByteArray())
                          + (id == 891390 ? object("extended", object("compat_tools", tools())) : QByteArray())) + '\x08';
    }
};

QByteArray joined(const QByteArrayList &strings)
{
    QByteArray out;
    for (const QByteArray &string : strings)
        out += string + '\0';
    return out;
}

struct App {
    quint32 id;
    QByteArray title;
    QByteArray type = "game";
    QByteArray systems = "windows";
    bool cloud = false;
};

QByteArray packages(const QList<QPair<quint32, QList<quint32>>> &list)
{
    const Binary vdf;
    QByteArray out = number(0x06565528) + number(1);
    for (const auto &[package, apps] : list) {
        QByteArray ids;
        for (int i = 0; i < apps.size(); ++i)
            ids += vdf.integer(QByteArray::number(i), apps[i]);
        out += number(package) + QByteArray(32, 'x') + vdf.object(QByteArray::number(package), vdf.object("appids", ids)) + '\x08';
    }
    return out + number(0xFFFFFFFF);
}

QByteArray singleFile(const QList<App> &apps, bool table)
{
    QByteArrayList strings;
    const Binary vdf{table ? &strings : nullptr};
    QByteArray entries;
    for (const App &app : apps) {
        const QByteArray body = QByteArray(60, 'x') + vdf.app(app.id, app.title, app.type, app.systems, app.cloud);
        entries += number(app.id) + number(quint64(body.size())) + body;
    }
    entries += number(0);
    if (!table)
        return number(0x07564428) + number(1) + entries;
    return number(0x07564429) + number(1) + number(quint64(16 + entries.size()), 8) + entries
        + number(quint64(strings.size())) + joined(strings);
}

QByteArray shard(const QList<App> &apps)
{
    QByteArrayList strings;
    const Binary vdf{&strings};
    QByteArray index, data;
    for (const App &app : apps) {
        const QByteArray body = QByteArray(20, 'x') + vdf.app(app.id, app.title, app.type, app.systems, app.cloud);
        const QByteArray summary(62, 'x');
        index += number(app.id) + number(quint64(data.size())) + number(quint64(body.size()))
            + number(quint64(summary.size())) + summary;
        data += body;
    }
    const QByteArray table = joined(strings);
    return number(0x0756442A) + number(1) + number(0) + number(256) + number(quint64(apps.size()))
        + number(quint64(index.size())) + number(quint64(strings.size())) + number(quint64(table.size()))
        + number(quint64(data.size())) + number(0) + number(0) + index + table + data;
}
}

class LibraryTests : public QObject {
    Q_OBJECT

    std::unique_ptr<QTemporaryDir> m_home;
    LibraryPaths m_paths;

    void write(const QString &path, const QByteArray &text)
    {
        const QString full = path.startsWith(u'/') ? path : m_home->filePath(path);
        QVERIFY(QDir().mkpath(QFileInfo(full).path()));
        QFile file(full);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(text);
    }

    void steamApp(const QString &root, const QByteArray &id, const QByteArray &name,
                  const QByteArray &folder, const QByteArray &flags = "4")
    {
        write(root + u"/steamapps/appmanifest_"_s + QString::fromLatin1(id) + u".acf"_s,
              "\"AppState\"\n{\n\"appid\" \"" + id + "\"\n\"name\" \"" + name + "\"\n\"StateFlags\" \"" + flags
                  + "\"\n\"installdir\" \"" + folder + "\"\n\"LastPlayed\" \"0\"\n\"SizeOnDisk\" \"2147483648\"\n}\n");
    }

    QJsonArray games(const QStringList &sources) const
    {
        return scanLibrary(m_paths, sources).value("games"_L1).toArray();
    }

    QHash<QString, QByteArray> copySamples(const QStringList &files)
    {
        QHash<QString, QByteArray> whole;
        for (const QString &file : files) {
            QFile sample(QFINDTESTDATA(u"heroic/"_s + file));
            if (!sample.open(QIODevice::ReadOnly))
                qFatal("missing sample %s", qPrintable(file));
            whole[file] = sample.readAll();
            write(u".config/heroic/"_s + file, whole[file]);
        }
        return whole;
    }

    QStringList available() const
    {
        QStringList titles;
        for (const QJsonValue &game : scanAvailable(m_paths).value("games"_L1).toArray())
            titles << game["title"_L1].toString();
        return titles;
    }

    const QString kSteam = u".local/share/Steam"_s;

private slots:
    void init()
    {
        m_home = std::make_unique<QTemporaryDir>();
        m_paths.home = m_home->path();
        m_paths.runtime = m_home->path();
        m_paths.heroicBin = m_home->filePath(u"heroic-bin"_s);
    }

    void vdfReadsEscapesNestingAndAnyCase()
    {
        const VdfNode root = parseVdf("// note\n\"A\" { \"Name\" \"say \\\"hi\\\" {x}\" \"b\" { \"C\" \"1\" } }");
        QCOMPARE(root.at({u"a"_s}).value(u"name"_s), u"say \"hi\" {x}"_s);
        QCOMPARE(root.at({u"A"_s, u"B"_s}).value(u"c"_s), u"1"_s);
        QVERIFY(root.at({u"missing"_s, u"B"_s}).values.isEmpty());
    }

    void vdfSurvivesDamagedFiles()
    {
        parseVdf("\"a\" { \"b\" \"unterminated");
        parseVdf("} } {");
        parseVdf(QByteArray("\"a\" {").repeated(100000));
    }

    void steamListsOnlyInstalledGames()
    {
        steamApp(kSteam, "10", "Real Game", "Real");
        steamApp(kSteam, "11", "Update waiting", "Waiting", "6");
        steamApp(kSteam, "12", "Still downloading", "Partial", "1026");
        steamApp(kSteam, "228980", "Steamworks Common Redistributables", "Steamworks Shared");
        steamApp(kSteam, "3086180", "Proton Voice Files", "Proton Voice Files");
        steamApp(kSteam, "1161040", "Proton BattlEye Runtime", "Proton BattlEye Runtime");
        steamApp(kSteam, "13", "Proton 99", "Proton 99");
        write(kSteam + u"/steamapps/common/Proton 99/toolmanifest.vdf"_s, "x");

        const QJsonArray found = games({u"steam"_s});
        QCOMPARE(found.size(), 2);
        QCOMPARE(found[0]["title"_L1].toString(), u"Real Game"_s);
        QCOMPARE(found[0]["sizeGb"_L1].toDouble(), 2.0);
        QCOMPARE(found[0]["launch"_L1].toArray(), QJsonArray({u"steam"_s, u"-applaunch"_s, u"10"_s}));
        QVERIFY(found[0]["cover"_L1].isNull());
        QCOMPARE(found[1]["title"_L1].toString(), u"Update waiting"_s);
    }

    void steamFindsArtworkInEveryLayout()
    {
        const QString cache = kSteam + u"/appcache/librarycache/"_s;
        steamApp(kSteam, "1", "Hashed", "a");
        write(cache + u"1/abc/library_capsule.jpg"_s, "x");
        write(cache + u"1/def/library_hero.jpg"_s, "x");
        write(cache + u"1/def/library_hero_blur.jpg"_s, "x");
        write(cache + u"1/logo.png"_s, "x");
        steamApp(kSteam, "2", "Old", "b");
        write(cache + u"2_library_600x900.jpg"_s, "x");

        const QJsonArray found = games({u"steam"_s});
        QVERIFY(found[0]["cover"_L1].toString().endsWith("1/abc/library_capsule.jpg"_L1));
        QVERIFY(found[0]["hero"_L1].toString().endsWith("1/def/library_hero.jpg"_L1));
        QVERIFY(found[0]["logo"_L1].toString().endsWith("1/logo.png"_L1));
        QVERIFY(found[1]["cover"_L1].toString().endsWith("2_library_600x900.jpg"_L1));
    }

    void steamTakesActivityFromTheAccount()
    {
        steamApp(kSteam, "10", "Game", "Game");
        write(kSteam + u"/userdata/7/config/localconfig.vdf"_s,
              "\"UserLocalConfigStore\" { \"Software\" { \"valve\" { \"Steam\" { \"apps\" { \"10\" "
              "{ \"LastPlayed\" \"1797194909\" \"Playtime\" \"71\" } } } } } }");
        const QJsonArray found = games({u"steam"_s});
        QCOMPARE(found[0]["lastPlayed"_L1].toInteger(), 1797194909);
        QCOMPARE(found[0]["playtimeMinutes"_L1].toInt(), 71);
    }

    void steamReadsOtherDrivesOnce()
    {
        const QString drive = m_home->filePath(u"drive"_s);
        write(kSteam + u"/steamapps/libraryfolders.vdf"_s,
              "\"libraryfolders\" { \"0\" { \"path\" \"" + m_home->filePath(kSteam).toUtf8()
                  + "\" } \"1\" { \"path\" \"" + drive.toUtf8() + "\" } }");
        steamApp(kSteam, "1", "Here", "a");
        steamApp(drive, "2", "There", "b");
        const QJsonArray found = games({u"steam"_s});
        QCOMPARE(found.size(), 2);
        QCOMPARE(found[1]["installPath"_L1].toString(), drive + u"/steamapps/common/b"_s);
    }

    void steamListsTheGamesOfTheAccountThatAreNotInstalled_data()
    {
        QTest::addColumn<QString>("file");
        QTest::addColumn<QByteArray>("content");
        const QList<App> apps{{10, "Installed"}, {11, "Waiting"}, {12, "Zebra™", "Game"}, {13, "Tool", "Tool"},
                              {14, "Someone else's"}, {15, "Steam's"}};
        QTest::newRow("before 2024") << u"appinfo.vdf"_s << singleFile(apps, false);
        QTest::newRow("with a string table") << u"appinfo.vdf"_s << singleFile(apps, true);
        QTest::newRow("split") << u"appinfo/appinfo_00.vdf"_s << shard(apps);
    }

    void steamListsTheGamesOfTheAccountThatAreNotInstalled()
    {
        QFETCH(QString, file);
        QFETCH(QByteArray, content);
        const QString cache = kSteam + u"/appcache/"_s;
        write(cache + u"packageinfo.vdf"_s, packages({{0, {15}}, {7, {10, 11}}, {8, {12, 13, 99}}}));
        write(cache + file, content);
        write(cache + u"librarycache/12/library_600x900.jpg"_s, "x");
        write(kSteam + u"/userdata/7/config/localconfig.vdf"_s,
              "\"UserLocalConfigStore\" { \"Software\" { \"valve\" { \"Steam\" { \"apps\" { \"12\" "
              "{ \"LastPlayed\" \"1797194909\" \"Playtime\" \"71\" } } } } } }");
        steamApp(kSteam, "10", "Installed", "a");
        steamApp(kSteam, "11", "Waiting", "b", "1026");

        QCOMPARE(available(), QStringList({u"Waiting"_s, u"Zebra™"_s}));
        const QJsonValue game = scanAvailable(m_paths).value("games"_L1)[1];
        QCOMPARE(game["id"_L1].toString(), u"steam-12"_s);
        QCOMPARE(game["playtimeMinutes"_L1].toInt(), 71);
        QVERIFY(game["cover"_L1].toString().endsWith("12/library_600x900.jpg"_L1));
        QVERIFY(game["installPath"_L1].isNull());
        QCOMPARE(games({u"steam"_s}).size(), 1);
    }

    void steamMeasuresWhatThisSystemWouldInstall()
    {
        const QString cache = kSteam + u"/appcache/"_s;
        write(cache + u"packageinfo.vdf"_s, packages({{7, {1, 2}}}));
        write(cache + u"appinfo/appinfo_00.vdf"_s, shard({{1, "A Windows"}, {2, "B Native", "game", "windows,linux"}}));
        const QJsonValue found = scanAvailable(m_paths).value("games"_L1);
        QCOMPARE(found[0]["sizeGb"_L1].toDouble(), 3.0);
        QCOMPARE(found[0]["downloadGb"_L1].toDouble(), 30.0);
        QCOMPARE(found[1]["sizeGb"_L1].toDouble(), 5.0);
    }

    void steamListsTheFoldersToInstallOn()
    {
        const QString drive = m_home->filePath(u"drive"_s);
        QVERIFY(QDir().mkpath(drive + u"/steamapps"_s));
        QVERIFY(QDir().mkpath(m_home->filePath(kSteam + u"/steamapps"_s)));
        write(kSteam + u"/steamapps/libraryfolders.vdf"_s,
              "\"libraryfolders\" { \"0\" { \"path\" \"" + m_home->filePath(kSteam).toUtf8()
                  + "\" } \"10\" { \"path\" \"" + drive.toUtf8() + "\" \"label\" \"Games\" }"
                    " \"2\" { \"path\" \"/unplugged\" } \"x\" { \"path\" \"" + drive.toUtf8() + "\" } }");
        const QJsonArray folders = scanAvailable(m_paths).value("folders"_L1).toArray();
        QCOMPARE(folders.size(), 2);
        QCOMPARE(folders[0]["index"_L1].toInt(), 0);
        QCOMPARE(folders[0]["name"_L1].toString(), QString());
        QVERIFY(folders[0]["freeGb"_L1].toDouble() > 0);
        QVERIFY(folders[0]["totalGb"_L1].toDouble() >= folders[0]["freeGb"_L1].toDouble());
        QVERIFY(folders[0]["totalGb"_L1].toDouble() >= folders[0]["usedGb"_L1].toDouble());
        QCOMPARE(folders[0]["device"_L1], folders[1]["device"_L1]);
        QCOMPARE(folders[1]["index"_L1].toInt(), 10);
        QCOMPARE(folders[1]["name"_L1].toString(), u"Games"_s);
    }

    void steamTellsFoldersOfTheSameDiskApart()
    {
        QByteArray folders;
        for (const auto &name : {u"One"_s, u"Two"_s}) {
            QVERIFY(QDir().mkpath(m_home->filePath(name + u"/steamapps"_s)));
            folders += "\"" + QByteArray::number(name.size() + (name == "Two"_L1)) + "\" { \"path\" \"" + m_home->filePath(name).toUtf8()
                + "\" \"label\" \"Disk\" }";
        }
        write(kSteam + u"/steamapps/libraryfolders.vdf"_s, "\"libraryfolders\" { " + folders + " }");
        const QJsonValue found = scanAvailable(m_paths).value("folders"_L1);
        QCOMPARE(found[0]["name"_L1].toString(), u"Disk · One"_s);
        QCOMPARE(found[1]["name"_L1].toString(), u"Disk · Two"_s);
        QCOMPARE(found[1]["disk"_L1].toString(), u"Disk"_s);
    }

    void steamTellsHowInstallsAreGoing()
    {
        const auto manifest = [](const QByteArray &id, const QByteArray &flags, const QByteArray &rest) {
            return "\"AppState\" { \"appid\" \"" + id + "\" \"name\" \"Game\" \"StateFlags\" \"" + flags + "\" " + rest + " }";
        };
        const QString apps = kSteam + u"/steamapps/"_s;
        write(apps + u"appmanifest_1.acf"_s, manifest("1", "4", ""));
        write(apps + u"appmanifest_2.acf"_s, manifest("2", "1026", "\"BytesToStage\" \"1048576\" \"BytesStaged\" \"0\""));
        write(apps + u"appmanifest_3.acf"_s, manifest("3", "1026", "\"BytesToStage\" \"100\" \"BytesStaged\" \"100\""));
        write(apps + u"appmanifest_4.acf"_s, manifest("4", "1538", ""));
        write(apps + u"downloading/2/data/part"_s, QByteArray(524288, 'x'));
        QFile written(m_home->filePath(apps + u"downloading/2/data/part"_s));
        QVERIFY(written.open(QIODevice::ReadWrite));
        QCOMPARE(fsync(written.handle()), 0);
        write(kSteam + u"/logs/content_log.txt"_s,
              "[x] AppID 3 scheduler update : Priority First, not played for 0 seconds\n"
              "[x] AppID 2 scheduler update : Priority First, not played for 0 seconds\n"
              "[x] AppID 3 update canceled : Disabled (Suspended)\n"
              "[x] AppID 2 state changed : Update Required,Update Queued,\n"
              "[x] AppID 2 state changed : Update Required,Update Running,Update Started,\n"
              "[x] AppID 3 state changed : Update Required,Update Running,\n"
              "[x] AppID 3 state changed : Update Required,Update Started, (Suspended)\n");

        const auto byId = [this] {
            QMap<QString, QJsonObject> found;
            for (const QJsonValue &download : scanDownloads(m_paths).value("downloads"_L1).toArray())
                found.insert(download["id"_L1].toString(), download.toObject());
            return found;
        };
        auto found = byId();
        QCOMPARE(found.keys(), (QStringList{u"steam-2"_s, u"steam-3"_s, u"steam-4"_s}));
        QCOMPARE(found[u"steam-2"_s]["done"_L1].toDouble(), 524288.0);
        QCOMPARE(found[u"steam-2"_s]["total"_L1].toDouble(), 1048576.0);
        QCOMPARE(found[u"steam-3"_s]["done"_L1].toDouble(), 100.0);
        QCOMPARE(found[u"steam-4"_s]["state"_L1].toString(), u"paused"_s);
        QVERIFY(found[u"steam-2"_s]["turn"_L1].toInt() > found[u"steam-3"_s]["turn"_L1].toInt());
        QVERIFY(!scanDownloads(m_paths).value("stopped"_L1).toBool());
        QCOMPARE(found[u"steam-2"_s]["state"_L1].toString(), u"waiting"_s);

        char name[16] = {};
        prctl(PR_GET_NAME, name);
        prctl(PR_SET_NAME, "steam");
        write(u".steam/steam.pid"_s, QByteArray::number(getpid()) + "\n");
        found = byId();
        prctl(PR_SET_NAME, name);
        QCOMPARE(found[u"steam-2"_s]["state"_L1].toString(), u"active"_s);
        QCOMPARE(found[u"steam-3"_s]["state"_L1].toString(), u"waiting"_s);

        write(kSteam + u"/logs/content_log.txt"_s,
              "[x] AppID 2 state changed : Update Required,Update Running,\n"
              "[x] AppID 2 update canceled : Disabled (Suspended)\n"
              "[x] AppID 2 state changed : Update Required,Update Started, (Suspended)\n");
        QVERIFY(scanDownloads(m_paths).value("stopped"_L1).toBool());
        QCOMPARE(scanDownloads(m_paths).value("installed"_L1).toArray(), QJsonArray{u"steam-1"_s});
    }

    void steamTellsWhichGamesHaveUpdates()
    {
        const auto manifest = [this](const QByteArray &id, const QByteArray &flags, const QByteArray &staged) {
            write(kSteam + u"/steamapps/appmanifest_"_s + QString::fromLatin1(id) + u".acf"_s,
                  "\"AppState\" { \"appid\" \"" + id + "\" \"name\" \"Game\" \"StateFlags\" \"" + flags
                      + "\" \"BytesToStage\" \"100\" \"BytesStaged\" \"" + staged + "\" }");
        };
        manifest("1", "4", "100");
        manifest("2", "6", "100");
        manifest("3", "6", "40");
        manifest("4", "518", "40");
        manifest("5", "1026", "40");
        const QJsonObject found = scanDownloads(m_paths);
        QMap<QString, QJsonObject> downloads;
        for (const QJsonValue &download : found["downloads"_L1].toArray())
            downloads.insert(download["id"_L1].toString(), download.toObject());
        QCOMPARE(downloads.keys(), (QStringList{u"steam-2"_s, u"steam-3"_s, u"steam-4"_s, u"steam-5"_s}));
        QCOMPARE(downloads[u"steam-2"_s]["total"_L1].toDouble(), 0.0);
        QCOMPARE(downloads[u"steam-3"_s]["done"_L1].toDouble(), 40.0);
        QCOMPARE(downloads[u"steam-4"_s]["state"_L1].toString(), u"paused"_s);
        QVERIFY(downloads[u"steam-3"_s]["update"_L1].toBool());
        QVERIFY(!downloads[u"steam-5"_s]["update"_L1].toBool());
        QCOMPARE(found["installed"_L1].toArray().size(), 4);

        manifest("6", "4", "100");
        manifest("7", "4", "100");
        write(kSteam + u"/logs/content_log.txt"_s,
              "[2001-01-01 00:00:00] AppID 7 state changed : Fully Installed,Update Queued,\n"
              "[2999-01-01 00:00:00] AppID 1 state changed : Fully Installed,Update Queued,\n"
              "[2999-01-01 00:00:00] AppID 6 state changed : Fully Installed,Update Queued,\n"
              "[2999-01-01 00:00:01] AppID 1 state changed : Fully Installed,\n");
        const auto count = [this] { return scanDownloads(m_paths)["downloads"_L1].toArray().size(); };
        QCOMPARE(count(), 4);
        char name[16] = {};
        prctl(PR_GET_NAME, name);
        prctl(PR_SET_NAME, "steam");
        write(u".steam/steam.pid"_s, QByteArray::number(getpid()) + "\n");
        const auto open = count();
        prctl(PR_SET_NAME, name);
        QCOMPARE(open, 5);
    }

    void pausedGamesStayPausedWhileAnotherDownloads()
    {
        for (const QByteArray id : {"1", "2", "3"})
            write(kSteam + u"/steamapps/appmanifest_"_s + QString::fromLatin1(id) + u".acf"_s,
                  "\"AppState\" { \"appid\" \"" + id + "\" \"name\" \"Game\" \"StateFlags\" \"1026\" }");
        write(kSteam + u"/logs/content_log.txt"_s, "[x] AppID 2 state changed : Update Required,Update Queued,Update Running,\n");
        write(u".steam/steam.pid"_s, QByteArray::number(getpid()) + "\n");
        const auto states = [this] {
            char name[16] = {};
            prctl(PR_GET_NAME, name);
            prctl(PR_SET_NAME, "steam");
            const QJsonObject found = scanDownloads(m_paths);
            prctl(PR_SET_NAME, name);
            QStringList states{found["stopped"_L1].toBool() ? u"stopped"_s : u"going"_s};
            for (const QJsonValue &download : found["downloads"_L1].toArray())
                states << download["state"_L1].toString();
            return states;
        };
        QCOMPARE(states(), (QStringList{u"going"_s, u"waiting"_s, u"active"_s, u"waiting"_s}));
        write(u"omachine-steam-stopped"_s, "2\n3\n");
        QCOMPARE(states(), (QStringList{u"stopped"_s, u"paused"_s, u"active"_s, u"waiting"_s}));
        write(u"omachine-steam-stopped"_s, "");
        QCOMPARE(states(), (QStringList{u"stopped"_s, u"paused"_s, u"active"_s, u"paused"_s}));

        QFile marker(m_home->filePath(u"omachine-steam-stopped"_s));
        QVERIFY(marker.open(QIODevice::ReadWrite));
        QVERIFY(marker.setFileTime(QDateTime::currentDateTime().addDays(-1), QFileDevice::FileModificationTime));
        marker.close();
        QCOMPARE(states().first(), u"going"_s);
    }

    void steamTellsHowEachGameRuns()
    {
        const auto installed = [this](const QByteArray &id, const QByteArray &depot, const QByteArray &flags = "4") {
            write(kSteam + u"/steamapps/appmanifest_"_s + QString::fromLatin1(id) + u".acf"_s,
                  "\"AppState\" { \"appid\" \"" + id + "\" \"name\" \"Game " + id + "\" \"installdir\" \"" + id + "\" \"StateFlags\" \"" + flags
                      + "\" \"BytesToStage\" \"10\" \"BytesStaged\" \"4\" \"InstalledDepots\" { \"" + depot + "\" { \"size\" \"1\" } } }");
        };
        installed("1", "3");
        installed("2", "2", "6");
        installed("3", "1");
        installed("4", "1");
        for (const QByteArray proton : {"109", "111"}) {
            installed(proton, "1");
            write(kSteam + u"/steamapps/common/"_s + QString::fromLatin1(proton) + u"/toolmanifest.vdf"_s, "x");
        }
        write(kSteam + u"/compatibilitytools.d/GE/compatibilitytool.vdf"_s,
              "\"compatibilitytools\" { \"compat_tools\" { \"GE-Proton10-1\" { \"display_name\" \"GE-Proton10-1\" \"from_oslist\" \"windows\" } } }");
        write(kSteam + u"/config/config.vdf"_s,
              "\"InstallConfigStore\" { \"Software\" { \"Valve\" { \"Steam\" { \"CompatToolMapping\" {"
              " \"0\" { \"name\" \"proton_9\" } \"1\" { \"name\" \"scout\" } \"2\" { \"name\" \"proton-stable\" }"
              " \"3\" { \"name\" \"Gone\" } \"4\" { \"name\" \"\" } } } } } }");
        write(kSteam + u"/appcache/appinfo/appinfo_00.vdf"_s,
              shard({{1, "One", "game", "windows,linux"}, {2, "Two", "game", "windows,linux"}, {3, "Three"}, {891390, "Tools", "config"}}));

        const QJsonObject library = scanLibrary(m_paths, {u"steam"_s});
        const QJsonArray found = library.value("games"_L1).toArray();
        QCOMPARE(found.size(), 4);
        const auto runs = [&found](int i) {
            return QStringList{found[i]["tool"_L1].toString(), found[i]["system"_L1].toString()};
        };
        QCOMPARE(runs(0), (QStringList{u"native"_s, u"linux"_s}));
        QCOMPARE(runs(1), (QStringList{u"proton_11"_s, u"windows"_s}));
        QCOMPARE(runs(2), (QStringList{u"Gone"_s, u"windows"_s}));
        QCOMPARE(runs(3), (QStringList{QString(), QString()}));
        QCOMPARE(found[0]["systems"_L1].toArray(), (QJsonArray{u"windows"_s, u"linux"_s}));

        QStringList tools;
        for (const QJsonValue &tool : library.value("tools"_L1).toArray())
            tools << tool["title"_L1].toString();
        QCOMPARE(tools, (QStringList{u"Proton 11.0"_s, u"Proton 9.0"_s, u"GE-Proton10-1"_s}));

        const QJsonObject downloads = scanDownloads(m_paths);
        QCOMPARE(downloads["updating"_L1].toObject().keys(), QStringList{u"steam-2"_s});
        QCOMPARE(downloads["updating"_L1]["steam-2"_L1]["done"_L1].toDouble(), 4.0);
        QCOMPARE(downloads["tools"_L1].toObject().keys(), (QStringList{u"steam-1"_s, u"steam-2"_s, u"steam-3"_s}));
    }

    void steamTellsHowTheCloudIsGoing()
    {
        const QStringList states{u"synchronized"_s, u"synchronized"_s, u"changesincloud"_s, u"new"_s, u"synchronized"_s, QString()};
        QString apps;
        QList<App> catalog;
        for (int i = 0; i < states.size(); ++i) {
            const QString id = QString::number(i + 1);
            steamApp(kSteam, id.toLatin1(), "Game " + id.toLatin1(), id.toLatin1());
            apps += u"\"%1\" { \"cloud\" { \"last_sync_state\" \"%2\" } }"_s.arg(id, states[i]);
            if (i < 5)
                catalog << App{quint32(i + 1), "Game", "game", "windows", i != 4};
        }
        const auto account = [this](const QString &user, const QString &content) {
            write(kSteam + u"/userdata/"_s + user + u"/config/localconfig.vdf"_s,
                  (u"\"UserLocalConfigStore\" { \"Software\" { \"Valve\" { \"Steam\" { \"apps\" { "_s + content + u" } } } } }"_s).toUtf8());
        };
        account(u"7"_s, apps);
        write(kSteam + u"/userdata/7/1/remotecache.vdf"_s, "\"1\" { \"ChangeNumber\" \"3\" \"save.dat\" { \"syncstate\" \"1\" } }");
        write(kSteam + u"/userdata/7/2/remotecache.vdf"_s, "\"2\" { \"ChangeNumber\" \"0\" }");
        write(kSteam + u"/appcache/appinfo/appinfo_00.vdf"_s, shard(catalog));

        const auto clouds = [this] {
            QStringList found;
            for (const QJsonValue &game : games({u"steam"_s}))
                found << game["cloud"_L1].toString();
            return found;
        };
        QCOMPARE(clouds(), (QStringList{u"synced"_s, u"used"_s, u"changes"_s, u"used"_s, u"none"_s, QString()}));
        QVERIFY(games({u"steam"_s})[0]["cloudSynced"_L1].toInteger() > 0);

        account(u"8"_s, u"\"1\" { \"LastPlayed\" \"5\" }"_s);
        QCOMPARE(clouds()[0], u"used"_s);
    }

    void steamPrefersTheSplitCache()
    {
        const QString cache = kSteam + u"/appcache/"_s;
        write(cache + u"packageinfo.vdf"_s, packages({{7, {1, 2}}}));
        write(cache + u"appinfo.vdf"_s, singleFile({{1, "Old name"}, {2, "Only here"}}, true));
        write(cache + u"appinfo/appinfo_0a.vdf"_s, shard({{1, "New name"}}));
        QCOMPARE(available(), QStringList({u"New name"_s, u"Only here"_s}));
    }

    void steamSurvivesDamagedCaches()
    {
        QVERIFY(available().isEmpty());
        const QString cache = kSteam + u"/appcache/"_s;
        const QByteArray owned = packages({{7, {1, 2}}, {8, {3}}});
        const QByteArray split = shard({{1, "One"}, {2, "Two"}});
        const QByteArray single = singleFile({{1, "One"}, {2, "Two"}}, true);

        write(cache + u"packageinfo.vdf"_s, owned);
        for (const auto &[name, whole] : {std::pair(u"appinfo/appinfo_00.vdf"_s, split), {u"appinfo.vdf"_s, single}}) {
            for (qsizetype size = 0; size < whole.size(); ++size) {
                write(cache + name, whole.first(size));
                available();
            }
            for (qsizetype i = 0; i < whole.size(); ++i) {
                QByteArray damaged = whole;
                damaged[i] = '\xff';
                write(cache + name, damaged);
                available();
            }
            QVERIFY(QFile::remove(m_home->filePath(cache + name)));
        }
        write(cache + u"appinfo/appinfo_00.vdf"_s, split);
        QCOMPARE(available().size(), 2);
        for (qsizetype size = 0; size < owned.size(); ++size) {
            write(cache + u"packageinfo.vdf"_s, owned.first(size));
            available();
        }
        write(cache + u"packageinfo.vdf"_s, number(0x06565528) + number(1) + number(5) + QByteArray(32, 'x') + QByteArray("\0a\0", 3).repeated(100000));
        QVERIFY(available().isEmpty());
    }

    void heroicGamesKeepTheirWine()
    {
        write(u"heroic-bin/legendary"_s, "x");
        write(u".config/heroic/legendaryConfig/legendary/installed.json"_s,
              "{\"App\":{\"title\":\"Epic Game\",\"install_path\":\"" + m_home->filePath(u"epic"_s).toUtf8()
                  + "\",\"executable\":\"redlauncher.exe\"}}");
        write(u"epic/REDlauncher.exe"_s, "x");
        write(u".config/heroic/GamesConfig/App.json"_s,
              "{\"App\":{\"winePrefix\":\"/p\",\"wineVersion\":{\"bin\":\"/w/proton\",\"type\":\"proton\"}}}");
        const QJsonObject game = games({u"epic"_s})[0].toObject();
        QCOMPARE(game["launch"_L1].toArray(),
                 QJsonArray({m_home->filePath(u"heroic-bin/legendary"_s), u"launch"_s, u"App"_s,
                             u"--skip-version-check"_s, u"--override-exe"_s, m_home->filePath(u"epic/REDlauncher.exe"_s),
                             u"--no-wine"_s, u"--wrapper"_s, u"'/w/proton' 'waitforexitandrun'"_s}));
        QCOMPARE(game["prefix"_L1].toString(), u"/p"_s);
        QVERIFY(game["env"_L1].toArray().contains(u"STEAM_COMPAT_DATA_PATH=/p"_s));
    }

    void protonRunsInTheContainerItAsksFor()
    {
        write(u"heroic-bin/legendary"_s, "x");
        write(u".config/heroic/legendaryConfig/legendary/installed.json"_s, "{\"App\":{\"title\":\"Epic Game\"}}");
        write(u"it's/toolmanifest.vdf"_s, "\"manifest\"\n{\n\"require_tool_appid\" \"99\"\n}\n");
        write(u".config/heroic/GamesConfig/App.json"_s,
              "{\"App\":{\"winePrefix\":\"/p\",\"wineVersion\":{\"bin\":\"" + m_home->filePath(u"it's/proton"_s).toUtf8()
                  + "\",\"type\":\"proton\"},\"enableFsync\":false,"
                    "\"enviromentOptions\":[{\"key\":\"DXVK_HUD\",\"value\":\"fps\"}],"
                    "\"wrapperOptions\":[{\"exe\":\"mangohud\",\"args\":\"--dlsym\"}]}}");
        const auto wrapper = [this] {
            QString command = games({u"epic"_s})[0]["launch"_L1].toArray().last().toString();
            command.replace(u"'\"'\"'"_s, u"\x01"_s).replace(u'\'', u'"').replace(u'\x01', u'\'');
            return QProcess::splitCommand(command);
        };
        const QStringList direct{u"mangohud"_s, u"--dlsym"_s, m_home->filePath(u"it's/proton"_s), u"waitforexitandrun"_s};
        QCOMPARE(wrapper(), direct);
        steamApp(kSteam, "99", "Runtime", "Runtime_4");
        write(kSteam + u"/steamapps/common/Runtime_4/_v2-entry-point"_s, "x");
        QCOMPARE(wrapper(), QStringList({u"mangohud"_s, u"--dlsym"_s, m_home->filePath(kSteam + u"/steamapps/common/Runtime_4/_v2-entry-point"_s),
                                         u"--verb=waitforexitandrun"_s, u"--"_s}) + direct.mid(2));
        const QJsonArray env = games({u"epic"_s})[0]["env"_L1].toArray();
        QVERIFY(env.contains(u"DXVK_HUD=fps"_s) && env.contains(u"PROTON_NO_FSYNC=1"_s));
    }

    void gogGamesTakeTheirNameAndArtFromTheLibrary()
    {
        write(u"heroic-bin/gogdl"_s, "x");
        write(u".config/heroic/gog_store/auth.json"_s, "{}");
        write(u".config/heroic/gog_store/installed.json"_s,
              "{\"installed\":["
              "{\"appName\":\"1\",\"platform\":\"windows\",\"install_path\":\"/g/One\",\"install_size\":\"1.50 GiB\"},"
              "{\"appName\":\"2\",\"platform\":\"linux\",\"install_path\":\"/g/Two\",\"install_size\":\"512 MiB\"},"
              "{\"appName\":\"3\",\"is_dlc\":true}]}");
        write(u".config/heroic/store_cache/gog_library.json"_s,
              "{\"games\":[{\"app_name\":\"1\",\"title\":\"Game One\",\"art_square\":\"https://x/a.jpg\"}]}");
        write(u".config/heroic/store/timestamp.json"_s,
              "{\"1\":{\"lastPlayed\":\"2026-01-02T03:04:05.000Z\",\"totalPlayed\":14},\"2\":{\"lastPlayed\":\"\"}}");
        const QString art = u".config/heroic/images-cache/"_s
            + QString::fromLatin1(QCryptographicHash::hash("https://x/a.jpg", QCryptographicHash::Sha256).toHex());
        write(art, "x");
        for (const auto *id : {"1", "2"})
            write(u".config/heroic/GamesConfig/"_s + QLatin1StringView(id) + u".json"_s,
                  QByteArray("{\"") + id + "\":{\"winePrefix\":\"/p\",\"wineVersion\":{\"bin\":\"/w/wine\"}}}");

        const QJsonArray found = games({u"gog"_s});
        QCOMPARE(found.size(), 2);
        QCOMPARE(found[0]["title"_L1].toString(), u"Game One"_s);
        QCOMPARE(found[0]["cover"_L1].toString(), m_home->filePath(art));
        QCOMPARE(found[0]["sizeGb"_L1].toDouble(), 1.5);
        QCOMPARE(found[0]["playtimeMinutes"_L1].toInt(), 14);
        QCOMPARE(found[0]["lastPlayed"_L1].toInteger(), 1767323045);
        QVERIFY(found[0]["launch"_L1].toArray().contains(u"--wine"_s));
        QCOMPARE(found[1]["title"_L1].toString(), u"Two"_s);
        QCOMPARE(found[1]["sizeGb"_L1].toDouble(), 0.5);
        QCOMPARE(found[1]["lastPlayed"_L1].toInteger(), 0);
        QVERIFY(found[1]["launch"_L1].toArray().contains(u"linux"_s));
        QVERIFY(!found[1]["launch"_L1].toArray().contains(u"--wine"_s));
    }

    void epicGamesUseTheImagesHeroicKept()
    {
        write(u"heroic-bin/legendary"_s, "x");
        write(u".config/heroic/legendaryConfig/legendary/installed.json"_s, "{\"App\":{\"title\":\"Epic Game\"}}");
        write(u".config/heroic/legendaryConfig/legendary/metadata/App.json"_s,
              "{\"metadata\":{\"keyImages\":[{\"type\":\"DieselGameBox\",\"url\":\"https://x/wide.jpg\"},"
              "{\"type\":\"DieselGameBoxTall\",\"url\":\"https://x/tall.jpg\"}]}}");
        const auto cached = [](const QByteArray &url) {
            return u".config/heroic/images-cache/"_s
                + QString::fromLatin1(QCryptographicHash::hash(url, QCryptographicHash::Sha256).toHex());
        };
        write(cached("https://x/wide.jpg"), "x");
        write(cached("https://x/tall.jpg?h=400&resize=1&w=300"), "x");
        const QJsonArray found = games({u"epic"_s});
        QCOMPARE(found[0]["hero"_L1].toString(), m_home->filePath(cached("https://x/wide.jpg")));
        QCOMPARE(found[0]["cover"_L1].toString(), m_home->filePath(cached("https://x/tall.jpg?h=400&resize=1&w=300")));
        QVERIFY(found[0]["logo"_L1].isNull());
    }

    void gogGamesInstallTheirComponentsFirst()
    {
        const QString heroic = u".config/heroic/"_s;
        write(u"heroic-bin/gogdl"_s, "x");
        write(heroic + u"gog_store/auth.json"_s, "{}");
        write(heroic + u"gog_store/installed.json"_s, "{\"installed\":[{\"appName\":\"1\",\"platform\":\"windows\",\"install_path\":\"/g/One\"}]}");
        write(heroic + u"GamesConfig/1.json"_s,
              "{\"1\":{\"winePrefix\":\"/p\",\"wineVersion\":{\"bin\":\"/w/proton\",\"type\":\"proton\"}}}");
        write(heroic + u"gogdlConfig/heroic_gogdl/manifests/1"_s,
              "{\"version\":2,\"scriptInterpreter\":true,\"dependencies\":[\"openAL\",\"XNA\",\"missing\"]}");
        write(heroic + u"tools/redist/gog/.gogdl-redist-manifest"_s,
              "{\"depots\":[{\"dependencyId\":\"openAL\",\"executable\":{\"path\":\"__redist/openAL/oalinst.exe\",\"arguments\":\"/S\"}},"
              "{\"dependencyId\":\"other\",\"executable\":{\"path\":\"__redist/other/a.exe\",\"arguments\":\"\"}},"
              "{\"dependencyId\":\"missing\",\"executable\":{\"path\":\"__redist/missing/a.exe\",\"arguments\":\"\"}},"
              "{\"dependencyId\":\"XNA\",\"executable\":{\"path\":\"__redist/XNA/x.msi\",\"arguments\":\"/qn\"}}]}");
        for (const auto &file : {u"ISI/scriptinterpreter.exe"_s, u"openAL/oalinst.exe"_s, u"other/a.exe"_s, u"XNA/x.msi"_s})
            write(heroic + u"tools/redist/gog/__redist/"_s + file, "x");
        const QString redist = m_home->filePath(heroic + u"tools/redist/gog/__redist/"_s);

        const QJsonArray setup = games({u"gog"_s})[0]["setup"_L1].toArray();
        QCOMPARE(setup.size(), 3);
        QCOMPARE(setup[0][2].toString(), redist + u"ISI/scriptinterpreter.exe"_s);
        QVERIFY(setup[0].toArray().contains(u"/DIR=Z:\\g\\One"_s));
        QCOMPARE(setup[1].toArray(), QJsonArray({u"/w/proton"_s, u"waitforexitandrun"_s, redist + u"openAL/oalinst.exe"_s, u"/S"_s}));
        QCOMPARE(setup[2].toArray(), QJsonArray({u"/w/proton"_s, u"waitforexitandrun"_s, u"msiexec"_s, u"/i"_s, redist + u"XNA/x.msi"_s, u"/qn"_s}));
    }

    void damagedHeroicFilesNeverStopTheRest()
    {
        write(u"heroic-bin/legendary"_s, "x");
        write(u"heroic-bin/gogdl"_s, "x");
        write(u"heroic-bin/nile"_s, "x");
        write(u".config/heroic/gog_store/auth.json"_s, "{}");
        steamApp(kSteam, "10", "Game", "Game");
        const QStringList files{u"legendaryConfig/legendary/installed.json"_s, u"gog_store/installed.json"_s,
                                u"store_cache/gog_library.json"_s, u"store/timestamp.json"_s,
                                u"GamesConfig/Sunflower.json"_s, u"GamesConfig/2000000001.json"_s,
                                u"nile_config/nile/installed.json"_s, u"store_cache/nile_library.json"_s};
        const QHash<QString, QByteArray> whole = copySamples(files);
        QCOMPARE(games(allSources()).size(), 6);
        for (const QString &file : files) {
            QList<QByteArray> damaged{"", "null", "[]", "{}", "[null, 1, \"a\", [], {}]", "{\"installed\": 3, \"games\": {}, \"Sunflower\": []}"};
            for (qsizetype length = 1; length < whole[file].size(); length += 97)
                damaged << whole[file].first(length);
            for (const QByteArray &text : std::as_const(damaged)) {
                write(u".config/heroic/"_s + file, text);
                const QJsonArray found = games(allSources());
                QVERIFY2(std::any_of(found.begin(), found.end(), [](const auto &game) { return game["id"_L1] == "steam-10"_L1; }), text);
            }
            write(u".config/heroic/"_s + file, whole[file]);
        }
    }

    void readsAmazonGames()
    {
        const QString id = u"amzn1.adg.product.00000000-0000-4000-8000-000000000001"_s;
        write(u"heroic-bin/nile"_s, "x");
        copySamples({u"nile_config/nile/installed.json"_s, u"store_cache/nile_library.json"_s, u"GamesConfig/"_s + id + u".json"_s});
        const QByteArray image = QCryptographicHash::hash("https://images.example/E-square.jpg", QCryptographicHash::Sha256).toHex();
        write(u".config/heroic/images-cache/"_s + QString::fromLatin1(image), "x");
        const QJsonArray found = games({u"amazon"_s});
        QCOMPARE(found.size(), 2);
        QCOMPARE(found[0]["id"_L1].toString(), u"amazon-"_s + id);
        QCOMPARE(found[0]["title"_L1].toString(), u"Ember Valley"_s);
        QCOMPARE(found[0]["sizeGb"_L1].toDouble(), 0.1);
        QVERIFY(found[0]["cover"_L1].toString().endsWith(QString::fromLatin1(image)));
        QVERIFY(found[0]["env"_L1].toArray().contains(u"NILE_CONFIG_PATH="_s + m_home->filePath(u".config/heroic/nile_config"_s)));
        QCOMPARE(found[1]["title"_L1].toString(), u"Iron Lagoon"_s);
    }

    void settingsTurnSourcesOff()
    {
        QCOMPARE(enabledSources(m_paths), allSources());
        write(u".config/omachine/config.json"_s, "{\"sources\":{\"steam\":false}}");
        QVERIFY(!enabledSources(m_paths).contains(u"steam"_s));
        steamApp(kSteam, "10", "Game", "Game");
        const QJsonObject result = scanLibrary(m_paths, enabledSources(m_paths));
        QVERIFY(result.value("games"_L1).toArray().isEmpty());
        QCOMPARE(result.value("sources"_L1).toObject().value("steam"_L1).toBool(true), false);
    }
};

QTEST_GUILESS_MAIN(LibraryTests)
#include "library_tests.moc"
