#pragma once

#include <QHash>
#include <QSet>
#include <QString>
#include <QStringList>

// Every app in the packages Steam has cached. It includes refunded games: only
// the account's license cache tells them apart, and Omachine doesn't read it.
QSet<quint32> steamPackageApps(const QString &steam);

struct SteamGame {
    QString title;
    // For this system, or for Windows when there is no Linux version. In English and
    // without DLC, so what Steam ends up using can differ a little.
    qint64 size = 0;
    qint64 download = 0;
    QStringList systems;
    bool usesCloud = false;
    QHash<QString, QString> depots; // The system of each one made for a single system.
};

// What Steam can run a game with: a version of Proton, or a runtime for Linux games.
struct SteamTool {
    QString name;
    QString title;
    QString appId;
    bool runsWindows = false;
    QStringList aliases;
};

QHash<quint32, SteamGame> steamGames(const QString &steam, const QSet<quint32> &wanted, QList<SteamTool> *tools = nullptr);
