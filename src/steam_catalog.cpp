#include "steam_catalog.h"

#include "vdf.h"

#include <QDir>
#include <QFile>
#include <QStringList>
#include <QtEndian>

#include <algorithm>

// Both files are described in https://github.com/ValveResourceFormat/SteamAppInfo

using namespace Qt::StringLiterals;

namespace {
constexpr int kMaxDepth = 32;
constexpr qint64 kMaxFile = 512 * 1024 * 1024;
constexpr quint32 kPackages39 = 0x06565527;
constexpr quint32 kPackages40 = 0x06565528;
constexpr quint32 kApps40 = 0x07564428;
constexpr quint32 kApps41 = 0x07564429;
constexpr quint32 kApps42 = 0x0756442A;
constexpr quint32 kToolsApp = 891390;

QByteArray readFile(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) && file.size() <= kMaxFile ? file.readAll() : QByteArray();
}

// Once a read goes past the end, everything that follows reads as empty.
class Reader {
public:
    explicit Reader(QByteArrayView data) : m_data(data) {}

    bool ok() const { return m_ok; }

    QByteArrayView take(quint64 size)
    {
        if (!m_ok || size > quint64(m_data.size() - m_pos)) {
            m_ok = false;
            return {};
        }
        const QByteArrayView taken = m_data.sliced(m_pos, qsizetype(size));
        m_pos += qsizetype(size);
        return taken;
    }

    template <typename Number>
    Number number()
    {
        const QByteArrayView bytes = take(sizeof(Number));
        return m_ok ? qFromLittleEndian<Number>(bytes.data()) : Number{};
    }

    QByteArrayView text()
    {
        const qsizetype end = m_ok ? m_data.indexOf('\0', m_pos) : -1;
        if (end < 0) {
            m_ok = false;
            return {};
        }
        const QByteArrayView taken = take(quint64(end - m_pos));
        take(1);
        return taken;
    }

private:
    QByteArrayView m_data;
    qsizetype m_pos = 0;
    bool m_ok = true;
};

using Strings = QList<QByteArrayView>;

Strings readStrings(Reader &reader, quint32 count)
{
    Strings strings;
    for (quint32 i = 0; i < count && reader.ok(); ++i)
        strings << reader.text();
    return strings;
}

bool readNode(Reader &reader, VdfNode &node, const Strings *strings, int depth = 0)
{
    enum Type : quint8 { Object, Text, Int, Float, Pointer, Color = 6, UInt64, End, Int64 = 10 };
    while (reader.ok() && depth < kMaxDepth) {
        const auto type = reader.number<quint8>();
        if (type == End)
            return reader.ok();
        QByteArrayView name;
        if (strings) {
            const auto index = reader.number<quint32>();
            if (index >= quint32(strings->size()))
                return false;
            name = strings->at(index);
        } else {
            name = reader.text();
        }
        const QString key = QString::fromUtf8(name).toLower();
        switch (type) {
        case Object:
            if (!readNode(reader, node.children[key], strings, depth + 1))
                return false;
            break;
        case Text:
            node.values.insert(key, QString::fromUtf8(reader.text()));
            break;
        case Int:
        case Float:
        case Pointer:
        case Color:
            node.values.insert(key, QString::number(reader.number<qint32>()));
            break;
        case UInt64:
        case Int64:
            node.values.insert(key, QString::number(reader.number<qint64>()));
            break;
        default:
            return false;
        }
    }
    return false;
}

class Games {
public:
    Games(const QSet<quint32> &wanted, QList<SteamTool> *tools) : m_wanted(wanted), m_tools(tools) {}

    void readSingle(const QByteArray &file)
    {
        Reader reader(file);
        const auto magic = reader.number<quint32>();
        if (magic != kApps40 && magic != kApps41)
            return;
        reader.take(4);
        Strings strings;
        if (magic == kApps41) {
            Reader table(file);
            table.take(reader.number<quint64>());
            strings = readStrings(table, table.number<quint32>());
        }
        while (const auto id = reader.number<quint32>()) {
            const QByteArrayView entry = reader.take(reader.number<quint32>());
            add(id, entry, 60, magic == kApps41 ? &strings : nullptr);
        }
    }

    void readShard(const QByteArray &file)
    {
        Reader reader(file);
        if (reader.number<quint32>() != kApps42)
            return;
        reader.take(12);
        const auto apps = reader.number<quint32>();
        const auto indexSize = reader.number<quint32>();
        const auto stringCount = reader.number<quint32>();
        const auto stringsSize = reader.number<quint32>();
        const auto dataSize = reader.number<quint32>();
        reader.take(8);
        Reader index(reader.take(indexSize));
        Reader table(reader.take(stringsSize));
        const QByteArrayView data = reader.take(dataSize);
        if (!reader.ok())
            return;
        const Strings strings = readStrings(table, stringCount);
        for (quint32 i = 0; i < apps && index.ok(); ++i) {
            const auto id = index.number<quint32>();
            const auto offset = index.number<quint32>();
            const auto size = index.number<quint32>();
            index.take(index.number<quint32>());
            Reader entry(data);
            entry.take(offset);
            add(id, entry.take(size), 20, &strings);
        }
    }

    QHash<quint32, SteamGame> found;

private:
    void add(quint32 id, QByteArrayView entry, quint64 headerSize, const Strings *strings)
    {
        const bool listsTools = m_tools && id == kToolsApp;
        if (!listsTools && !m_wanted.contains(id))
            return;
        Reader reader(entry);
        reader.take(headerSize);
        VdfNode root;
        if (!readNode(reader, root, strings))
            return;
        if (listsTools) {
            readTools(root.at({u"appinfo"_s, u"extended"_s, u"compat_tools"_s}));
            return;
        }
        const VdfNode common = root.at({u"appinfo"_s, u"common"_s});
        SteamGame game;
        game.title = common.value(u"name"_s);
        if (common.value(u"type"_s).compare("game"_L1, Qt::CaseInsensitive) != 0 || game.title.isEmpty())
            return;
        measure(game, root.at({u"appinfo"_s, u"depots"_s}),
                common.value(u"oslist"_s).contains("linux"_L1) ? u"linux"_s : u"windows"_s);
        game.systems = common.value(u"oslist"_s).split(u',', Qt::SkipEmptyParts);
        game.usesCloud = root.at({u"appinfo"_s, u"ufs"_s}).value(u"quota"_s).toLongLong() > 0;
        const VdfNode depots = root.at({u"appinfo"_s, u"depots"_s});
        for (auto it = depots.children.cbegin(); it != depots.children.cend(); ++it) {
            const QString system = it->at({u"config"_s}).value(u"oslist"_s);
            if (system == "linux"_L1 || system == "windows"_L1)
                game.depots.insert(it.key(), system);
        }
        found.insert(id, game);
    }

    void readTools(const VdfNode &list)
    {
        m_tools->clear();
        for (auto it = list.children.cbegin(); it != list.children.cend(); ++it)
            *m_tools << SteamTool{it.key(), it->value(u"display_name"_s), it->value(u"appid"_s),
                                  it->value(u"from_oslist"_s) == "windows"_L1,
                                  it->value(u"aliases"_s).toLower().split(u',', Qt::SkipEmptyParts)};
    }

    static void measure(SteamGame &game, const VdfNode &depots, const QString &system)
    {
        for (const VdfNode &depot : depots.children) {
            const VdfNode config = depot.at({u"config"_s});
            const auto allows = [&config](const QString &key, const QString &wanted) {
                const QString value = config.value(key);
                return value.isEmpty() || value.split(u',').contains(wanted);
            };
            const bool extra = !depot.value(u"dlcappid"_s).isEmpty() || !depot.value(u"depotfromapp"_s).isEmpty()
                || !config.value(u"optionaldlc"_s).isEmpty() || config.value(u"lowviolence"_s) == "1"_L1;
            if (extra || !allows(u"oslist"_s, system) || !allows(u"language"_s, u"english"_s) || !allows(u"osarch"_s, u"64"_s))
                continue;
            const VdfNode manifest = depot.at({u"manifests"_s, u"public"_s});
            game.size += std::max(0LL, manifest.value(u"size"_s).toLongLong());
            game.download += std::max(0LL, manifest.value(u"download"_s).toLongLong());
        }
    }

    const QSet<quint32> &m_wanted;
    QList<SteamTool> *m_tools;
};

}

QSet<quint32> steamPackageApps(const QString &steam)
{
    const QByteArray file = readFile(steam + u"/appcache/packageinfo.vdf"_s);
    Reader reader(file);
    const auto magic = reader.number<quint32>();
    if (magic != kPackages39 && magic != kPackages40)
        return {};
    reader.take(4);
    QSet<quint32> apps;
    while (reader.ok()) {
        const auto package = reader.number<quint32>();
        if (package == 0xFFFFFFFF)
            break;
        reader.take(magic == kPackages40 ? 32 : 24);
        VdfNode root;
        if (!readNode(reader, root, nullptr))
            break;
        // Package 0 is Steam itself.
        if (package == 0)
            continue;
        const VdfNode ids = root.at({QString::number(package), u"appids"_s});
        for (const QString &id : ids.values)
            apps.insert(id.toUInt());
    }
    return apps;
}

QHash<quint32, SteamGame> steamGames(const QString &steam, const QSet<quint32> &wanted, QList<SteamTool> *tools)
{
    Games games(wanted, tools);
    games.readSingle(readFile(steam + u"/appcache/appinfo.vdf"_s));
    // Since November 2026 the cache is split; the new files win over an old one left behind.
    const QDir shards(steam + u"/appcache/appinfo"_s);
    for (const QString &name : shards.entryList({u"appinfo_*.vdf"_s}, QDir::Files))
        games.readShard(readFile(shards.filePath(name)));
    return games.found;
}
