#include "art.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QTemporaryDir>
#include <QTest>

using namespace Qt::StringLiterals;

class ArtTests : public QObject {
    Q_OBJECT

    std::unique_ptr<QTemporaryDir> m_home;
    LibraryPaths m_paths;
    QStringList m_asked;

    void write(const QString &path, const QByteArray &text)
    {
        const QString full = m_home->filePath(path);
        QVERIFY(QDir().mkpath(QFileInfo(full).path()));
        QFile file(full);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(text);
    }

    Reply answer(const QUrl &url)
    {
        m_asked << url.toString();
        const QString path = url.path();
        if (url.host() == "gamesdb.gog.com"_L1)
            return {200, "{\"game\":{\"releases\":[{\"platform_id\":\"steam\",\"external_id\":\"../7\"},"
                         "{\"platform_id\":\"gog\",\"external_id\":\"1\"},{\"platform_id\":\"steam\",\"external_id\":\"77\"}]}}"};
        if (path.endsWith("/77/logo_2x.png"_L1))
            return {200, "\x89PNG\r\n..."};
        if (path.endsWith("/77/library_hero.jpg"_L1))
            return {200, "\xff\xd8\xff..."};
        return {404, "<html>"};
    }

private slots:
    void init()
    {
        m_home = std::make_unique<QTemporaryDir>();
        m_paths.home = m_home->path();
        m_paths.heroicBin = m_home->filePath(u"heroic-bin"_s);
        m_asked.clear();
        write(u"heroic-bin/legendary"_s, "x");
        write(u".config/heroic/legendaryConfig/legendary/installed.json"_s, "{\"App\":{\"title\":\"Game\"}}");
        write(u".config/heroic/icons/App.jpg"_s, "x");
    }

    void downloadsOnceAndTheScannerUsesIt()
    {
        const Fetch fetch = [this](const QUrl &url) { return answer(url); };
        QCOMPARE(fetchMissingArt(m_paths, allSources(), fetch), 1);
        const QJsonValue game = scanLibrary(m_paths, allSources()).value("games"_L1).toArray()[0];
        QCOMPARE(game["logo"_L1].toString(), m_paths.art(u"epic-App"_s) + u"/logo"_s);
        QCOMPARE(game["hero"_L1].toString(), m_paths.art(u"epic-App"_s) + u"/hero"_s);
        QCOMPARE(game["cover"_L1].toString(), m_home->filePath(u".config/heroic/icons/App.jpg"_s));

        m_asked.clear();
        QCOMPARE(fetchMissingArt(m_paths, allSources(), fetch), 0);
        QCOMPARE(m_asked, QStringList());
    }

    void aFailureIsTriedAgain()
    {
        QCOMPARE(fetchMissingArt(m_paths, allSources(), [](const QUrl &) { return Reply{}; }), 0);
        QCOMPARE(fetchMissingArt(m_paths, allSources(), [this](const QUrl &url) {
            return url.path().contains("hero"_L1) ? Reply{503, {}} : answer(url);
        }), 1);
        m_asked.clear();
        QCOMPARE(fetchMissingArt(m_paths, allSources(), [this](const QUrl &url) { return answer(url); }), 1);
        QVERIFY(m_asked.filter(u"logo"_s).isEmpty());
        QVERIFY(QFileInfo::exists(m_paths.art(u"epic-App"_s) + u"/hero"_s));
    }

    void pagesArentSavedAsImages()
    {
        const Fetch portal = [this](const QUrl &url) {
            return url.host() == "gamesdb.gog.com"_L1 ? answer(url) : Reply{200, "<html>log in</html>"};
        };
        QCOMPARE(fetchMissingArt(m_paths, allSources(), portal), 0);
        QVERIFY(!QFileInfo::exists(m_paths.art(u"epic-App"_s) + u"/logo"_s));
    }
};

QTEST_GUILESS_MAIN(ArtTests)
#include "art_tests.moc"
