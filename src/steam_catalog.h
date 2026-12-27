#pragma once

#include <QHash>
#include <QSet>
#include <QString>

// Every app in the packages Steam has cached. It includes refunded games: only
// the account's license cache tells them apart, and Omachine doesn't read it.
QSet<quint32> steamPackageApps(const QString &steam);

QHash<quint32, QString> steamGameTitles(const QString &steam, const QSet<quint32> &wanted);
