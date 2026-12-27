#include "library.h"

#include <QDir>
#include <QJsonDocument>

#include <cstdio>
#include <cstring>

int main(int argc, char *argv[])
{
    LibraryPaths paths;
    paths.home = QDir::homePath();

    QJsonObject library;
    if (argc == 1) {
        library = scanLibrary(paths, enabledSources(paths));
    } else if (argc == 2 && std::strcmp(argv[1], "--available") == 0) {
        library = scanAvailable(paths);
    } else if (argc == 2 && std::strcmp(argv[1], "--downloads") == 0) {
        library = scanDownloads(paths);
    } else if (argc == 3 && std::strcmp(argv[1], "--sources") == 0) {
        library = scanLibrary(paths, QString::fromLocal8Bit(argv[2]).split(u',', Qt::SkipEmptyParts));
    } else {
        std::fputs("usage: omachine-library [--sources steam,epic,gog,sideload,amazon | --available | --downloads]\n", stderr);
        return 2;
    }

    const QByteArray json = QJsonDocument(library).toJson(QJsonDocument::Compact) + '\n';
    return std::fwrite(json.constData(), 1, json.size(), stdout) == size_t(json.size()) ? 0 : 1;
}
