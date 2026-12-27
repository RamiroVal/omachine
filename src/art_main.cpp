#include "art.h"

#include <QCoreApplication>
#include <QDir>
#include <QEventLoop>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>

#include <cstdio>

using namespace Qt::StringLiterals;

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    LibraryPaths paths;
    paths.home = QDir::homePath();

    const QStringList arguments = app.arguments().mid(1);
    QStringList sources;
    if (arguments.isEmpty()) {
        sources = enabledSources(paths);
    } else if (arguments.size() == 2 && arguments[0] == "--sources"_L1) {
        sources = arguments[1].split(u',', Qt::SkipEmptyParts);
    } else {
        std::fputs("usage: omalauncher-art [--sources epic,gog,amazon]\n", stderr);
        return 2;
    }

    QNetworkAccessManager network;
    const Fetch fetch = [&network](const QUrl &url) {
        QNetworkRequest request(url);
        request.setTransferTimeout(15000);
        request.setHeader(QNetworkRequest::UserAgentHeader, u"OmaLauncher"_s);
        QNetworkReply *reply = network.get(request);
        QObject::connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received, qint64) {
            if (received > 16 * 1024 * 1024)
                reply->abort();
        });
        QEventLoop loop;
        QObject::connect(reply, &QNetworkReply::finished, &loop, &QEventLoop::quit);
        loop.exec();
        Reply result;
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        // A download cut short has a 200 too.
        if (reply->error() == QNetworkReply::NoError || status >= 400)
            result = {status, reply->readAll()};
        delete reply;
        return result;
    };
    std::printf("%d\n", fetchMissingArt(paths, sources, fetch));
}
