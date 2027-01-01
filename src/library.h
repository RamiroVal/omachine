#pragma once

#include <QJsonObject>
#include <QString>
#include <QStringList>

struct LibraryPaths {
    QString home;
    QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    QString heroicBin = qEnvironmentVariable(
        "OMACHINE_HEROIC_BIN", QStringLiteral("/opt/Heroic/resources/app.asar.unpacked/build/bin/x64/linux"));

    QString steam() const { return home + QStringLiteral("/.local/share/Steam"); }
    QString heroic() const { return home + QStringLiteral("/.config/heroic"); }
    QString settings() const { return home + QStringLiteral("/.config/omachine/config.json"); }
    QString art(const QString &gameId) const
    {
        return home + QStringLiteral("/.cache/omachine/art/") + QString(gameId).replace(u'/', u'_');
    }
};

QStringList allSources();

QStringList enabledSources(const LibraryPaths &paths);

QJsonObject scanLibrary(const LibraryPaths &paths, const QStringList &sources);

// The games of the account that aren't installed, and where they could be. Only Steam's for now.
QJsonObject scanAvailable(const LibraryPaths &paths);

// What Steam is installing or updating, with its progress, what it already installed, and what
// each game was told to run with.
QJsonObject scanDownloads(const LibraryPaths &paths);
