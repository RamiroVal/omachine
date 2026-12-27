#include "library.h"

#include <QDir>
#include <QJsonDocument>

#include <cstdio>
#include <cstring>

int main(int argc, char *argv[])
{
    LibraryPaths paths;
    paths.home = QDir::homePath();

    QStringList sources;
    if (argc == 1) {
        sources = enabledSources(paths);
    } else if (argc == 3 && std::strcmp(argv[1], "--sources") == 0) {
        sources = QString::fromLocal8Bit(argv[2]).split(u',', Qt::SkipEmptyParts);
    } else {
        std::fputs("usage: omalauncher-library [--sources steam,epic,gog,sideload,amazon]\n", stderr);
        return 2;
    }

    const QByteArray json = QJsonDocument(scanLibrary(paths, sources)).toJson(QJsonDocument::Compact) + '\n';
    return std::fwrite(json.constData(), 1, json.size(), stdout) == size_t(json.size()) ? 0 : 1;
}
