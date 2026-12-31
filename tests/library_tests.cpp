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

using namespace Qt::StringLiterals;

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

    const QString kSteam = u".local/share/Steam"_s;

private slots:
    void init()
    {
        m_home = std::make_unique<QTemporaryDir>();
        m_paths.home = m_home->path();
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
