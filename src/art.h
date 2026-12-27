#pragma once

#include "library.h"

#include <QByteArray>
#include <QUrl>

#include <functional>

struct Reply {
    int status = 0;
    QByteArray body;
};
using Fetch = std::function<Reply(const QUrl &)>;

QString steamIdIn(const QByteArray &record);

int fetchMissingArt(const LibraryPaths &paths, const QStringList &sources, const Fetch &fetch);
