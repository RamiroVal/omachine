#include "art.h"

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QSaveFile>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace {
constexpr int kRetryDays = 30;

struct Art {
    QString file;
    QStringList names;
};

const QList<Art> &wantedArt()
{
    static const QList<Art> art{
        {u"logo"_s, {u"logo_2x.png"_s, u"logo.png"_s}},
        {u"hero"_s, {u"library_hero_2x.jpg"_s, u"library_hero.jpg"_s}},
        {u"cover"_s, {u"library_600x900_2x.jpg"_s, u"library_600x900.jpg"_s}},
    };
    return art;
}

bool isImage(const QByteArray &data)
{
    return data.startsWith("\x89PNG\r\n") || data.startsWith("\xff\xd8\xff");
}

bool save(const QString &path, const QByteArray &data)
{
    QSaveFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(data) == data.size() && file.commit();
}

bool isMissing(int status)
{
    return status == 403 || status == 404 || status == 410;
}

}

QString steamIdIn(const QByteArray &record)
{
    const QJsonArray releases = QJsonDocument::fromJson(record).object()
        .value("game"_L1).toObject().value("releases"_L1).toArray();
    for (const QJsonValue &release : releases) {
        const QString id = release["external_id"_L1].toString();
        const bool number = !id.isEmpty() && std::all_of(id.begin(), id.end(), [](QChar c) { return c >= u'0' && c <= u'9'; });
        if (release["platform_id"_L1].toString() == "steam"_L1 && number)
            return id;
    }
    return {};
}

int fetchMissingArt(const LibraryPaths &paths, const QStringList &sources, const Fetch &fetch)
{
    int updated = 0;
    const QJsonArray games = scanLibrary(paths, sources).value("games"_L1).toArray();
    for (const QJsonValue &game : games) {
        const QString source = game["source"_L1].toString();
        if (source != "epic"_L1 && source != "gog"_L1 && source != "amazon"_L1)
            continue;
        const QString folder = paths.art(game["id"_L1].toString());
        const QString checked = folder + u"/checked"_s;
        const QFileInfo last(checked);
        if (last.exists() && last.lastModified().daysTo(QDateTime::currentDateTime()) < kRetryDays)
            continue;

        const QString id = QString::fromLatin1(QUrl::toPercentEncoding(game["appId"_L1].toString()));
        const Reply record = fetch(QUrl(u"https://gamesdb.gog.com/platforms/"_s + source + u"/external_releases/"_s + id));
        if (record.status == 0)
            break;
        if (record.status != 200 && !isMissing(record.status))
            continue;
        if (!QDir().mkpath(folder))
            continue;

        bool complete = true, found = false;
        const QString steamId = record.status == 200 ? steamIdIn(record.body) : QString();
        for (const Art &art : steamId.isEmpty() ? QList<Art>() : wantedArt()) {
            const QString path = folder + u'/' + art.file;
            if (QFileInfo::exists(path))
                continue;
            for (const QString &name : art.names) {
                const Reply image = fetch(QUrl(u"https://shared.steamstatic.com/store_item_assets/steam/apps/"_s + steamId + u'/' + name));
                if (image.status == 200 && isImage(image.body)) {
                    if (save(path, image.body))
                        found = true;
                    else
                        complete = false;
                    break;
                }
                if (image.status != 200 && !isMissing(image.status)) {
                    complete = false;
                    break;
                }
            }
        }
        if (complete)
            save(checked, {});
        updated += found;
    }
    return updated;
}
