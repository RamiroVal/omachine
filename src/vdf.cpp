#include "vdf.h"

#include <QStringList>

namespace {
constexpr int kMaxDepth = 64;

enum class Token { End, Open, Close, Text };

class Reader {
public:
    explicit Reader(const QByteArray &text) : m_text(text) {}

    void readInto(VdfNode &node, int depth)
    {
        QString key;
        while (next(key) == Token::Text) {
            QString value;
            switch (next(value)) {
            case Token::Text:
                node.values.insert(key.toLower(), value);
                break;
            case Token::Open:
                if (depth >= kMaxDepth) {
                    m_pos = m_text.size();
                    return;
                }
                readInto(node.children[key.toLower()], depth + 1);
                break;
            default:
                return;
            }
        }
    }

private:
    Token next(QString &out)
    {
        skipBlanks();
        if (m_pos >= m_text.size())
            return Token::End;
        const char c = m_text.at(m_pos);
        if (c == '{' || c == '}') {
            ++m_pos;
            return c == '{' ? Token::Open : Token::Close;
        }

        QByteArray raw;
        if (c == '"') {
            for (++m_pos; m_pos < m_text.size() && m_text.at(m_pos) != '"'; ++m_pos) {
                if (m_text.at(m_pos) == '\\' && m_pos + 1 < m_text.size()) {
                    const char escaped = m_text.at(++m_pos);
                    raw += escaped == 'n' ? '\n' : escaped == 't' ? '\t' : escaped;
                } else {
                    raw += m_text.at(m_pos);
                }
            }
            ++m_pos;
        } else {
            while (m_pos < m_text.size() && !QByteArrayView(" \t\r\n{}\"").contains(m_text.at(m_pos)))
                raw += m_text.at(m_pos++);
        }
        out = QString::fromUtf8(raw);
        return Token::Text;
    }

    void skipBlanks()
    {
        while (m_pos < m_text.size()) {
            const char c = m_text.at(m_pos);
            if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
                ++m_pos;
            } else if (c == '/' && m_pos + 1 < m_text.size() && m_text.at(m_pos + 1) == '/') {
                while (m_pos < m_text.size() && m_text.at(m_pos) != '\n')
                    ++m_pos;
            } else {
                return;
            }
        }
    }

    const QByteArray &m_text;
    qsizetype m_pos = 0;
};

}

VdfNode VdfNode::at(const QStringList &path) const
{
    const VdfNode *node = this;
    for (const QString &key : path) {
        const auto it = node->children.constFind(key.toLower());
        if (it == node->children.constEnd())
            return {};
        node = &it.value();
    }
    return *node;
}

VdfNode parseVdf(const QByteArray &text)
{
    VdfNode root;
    Reader(text).readInto(root, 0);
    return root;
}
