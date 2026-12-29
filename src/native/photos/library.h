// The pictures and films on the phone, newest first, as rows of a page: a day's name, then lines of pictures that fill the
// page's width, each in its own shape. The list view that shows them only ever makes the lines on the screen.
#pragma once
#include "facts.h"
#include <QAbstractListModel>
#include <QFileSystemWatcher>
#include <QTimer>
#include <QVariant>

struct Item {
    QString path, raw;              // `raw`: the raw photo that was taken with it
    qint64 time = 0, bytes = 0, changed = 0;
    int width = 0, height = 0, seconds = 0;
    Kind kind = Kind::Photo;
};

class Library : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY watchingChanged)      // somebody is looking
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
    Q_PROPERTY(int count READ count NOTIFY changed)                 // what is shown
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(QVariantList folders READ folders NOTIFY changed)    // [{ name, path, count, cover }]
    Q_PROPERTY(QVariantMap filter READ filter WRITE setFilter NOTIFY filterChanged)      // { folder, kind, from, to, words }
    Q_PROPERTY(qreal width MEMBER m_width WRITE setWidth NOTIFY shapeChanged)
    Q_PROPERTY(qreal line MEMBER m_line WRITE setLine NOTIFY shapeChanged)              // how tall a line of pictures is, about
    Q_PROPERTY(qreal gap MEMBER m_gap WRITE setGap NOTIFY shapeChanged)
    Q_PROPERTY(qreal head MEMBER m_head WRITE setHead NOTIFY shapeChanged)              // a day's name
public:
    enum Role { Title = Qt::UserRole + 1, Tiles, Tall, Time };
    explicit Library(QObject *parent = nullptr);
    ~Library() override;

    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : int(m_rows.size()); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    bool watching() const { return m_watching; }
    void setWatching(bool on);
    bool ready() const { return m_ready; }
    int count() const { return int(m_shown.size()); }
    int total() const { return int(m_items.size()); }
    QVariantList folders() const { return m_folders; }
    QVariantMap filter() const { return m_filter; }
    void setFilter(const QVariantMap &f);
    void setWidth(qreal v);
    void setLine(qreal v);
    void setGap(qreal v);
    void setHead(qreal v);

    Q_INVOKABLE QVariantMap at(int i) const;                        // one of what is shown
    Q_INVOKABLE int indexOf(const QString &path) const;
    Q_INVOKABLE int rowOf(int i) const;
    Q_INVOKABLE QString monthAt(int row) const;
    // Gone from the phone: shown no more, before the folder is read again.
    Q_INVOKABLE void forget(const QStringList &paths);
    Q_INVOKABLE void look();

signals:
    void changed();
    void filterChanged();
    void shapeChanged();
    void watchingChanged();

private:
    struct Row { QString title; int first = 0, count = 0; qreal tall = 0; };
    void take(const QList<Item> &items, const QStringList &dirs);
    void sift();
    void lay();
    QList<Row> rows() const;
    static QString dayName(const QDate &d);

    QList<Item> m_items;
    QList<int> m_shown;             // of m_items
    QList<Row> m_rows;
    QVariantList m_folders;
    QVariantMap m_filter;
    QFileSystemWatcher m_watcher;
    QTimer m_soon, m_relay;
    bool m_ready = false, m_watching = false, m_looking = false, m_again = false, m_stale = true;
    qreal m_width = 0, m_line = 120, m_gap = 4, m_head = 48;
};
