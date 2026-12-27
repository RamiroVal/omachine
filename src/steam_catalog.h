#pragma once

#include <QHash>
#include <QSet>
#include <QString>

// Every app in the packages Steam has cached. It includes refunded games: only
// the account's license cache tells them apart, and Omachine doesn't read it.
QSet<quint32> steamPackageApps(const QString &steam);

struct SteamGame {
    QString title;
    // For this system, or for Windows when there is no Linux version. In English and
    // without DLC, so what Steam ends up using can differ a little.
    qint64 size = 0;
    qint64 download = 0;
};

QHash<quint32, SteamGame> steamGames(const QString &steam, const QSet<quint32> &wanted);
