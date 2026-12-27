#pragma once

#include <QByteArray>
#include <QHash>
#include <QString>

struct VdfNode {
    QHash<QString, QString> values;
    QHash<QString, VdfNode> children;

    QString value(const QString &key) const { return values.value(key.toLower()); }
    VdfNode at(const QStringList &path) const;
};

VdfNode parseVdf(const QByteArray &text);
