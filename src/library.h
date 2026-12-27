#pragma once

#include <QJsonObject>
#include <QString>
#include <QStringList>

struct LibraryPaths {
    QString home;
    QString heroicBin = QStringLiteral("/opt/Heroic/resources/app.asar.unpacked/build/bin/x64/linux");

    QString steam() const { return home + QStringLiteral("/.local/share/Steam"); }
    QString heroic() const { return home + QStringLiteral("/.config/heroic"); }
    QString settings() const { return home + QStringLiteral("/.config/omalauncher/config.json"); }
    QString art(const QString &gameId) const
    {
        return home + QStringLiteral("/.cache/omalauncher/art/") + QString(gameId).replace(u'/', u'_');
    }
};

QStringList allSources();

QStringList enabledSources(const LibraryPaths &paths);

QJsonObject scanLibrary(const LibraryPaths &paths, const QStringList &sources);
