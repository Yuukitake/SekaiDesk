#include "DeskGlassProvider.h"

#include <QMutexLocker>

DeskGlassProvider* DeskGlassProvider::s_instance = nullptr;

DeskGlassProvider::DeskGlassProvider()
    : QQuickImageProvider(QQuickImageProvider::Image)
{
    s_instance = this;
}

DeskGlassProvider::~DeskGlassProvider()
{
    if (s_instance == this)
        s_instance = nullptr;
}

QImage DeskGlassProvider::smoothBlur(const QImage& src, int passes)
{
    if (src.isNull() || src.width() < 4 || src.height() < 4)
        return src;

    QImage cur = src.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    const int n = qBound(1, passes, 4);
    for (int i = 0; i < n; ++i) {
        const int dw = qMax(12, cur.width() / 7);
        const int dh = qMax(12, cur.height() / 7);
        cur = cur.scaled(dw, dh, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
                 .scaled(src.width(), src.height(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    }
    return cur;
}

int DeskGlassProvider::storeRegionCapture(const QImage& img)
{
    if (!s_instance || img.isNull())
        return 0;
    QMutexLocker lock(&s_instance->m_mutex);
    const int id = s_instance->m_nextRegionId++;
    s_instance->m_regions.insert(id, img);
    s_instance->m_regionOrder.prepend(id);
    while (s_instance->m_regionOrder.size() > 8) {
        const int drop = s_instance->m_regionOrder.takeLast();
        s_instance->m_regions.remove(drop);
    }
    return id;
}

int DeskGlassProvider::storeWallpaperBlur(const QImage& img)
{
    if (!s_instance || img.isNull())
        return 0;
    QMutexLocker lock(&s_instance->m_mutex);
    s_instance->m_wallpaperBlur = img;
    return ++s_instance->m_wallpaperRev;
}

QImage DeskGlassProvider::requestImage(const QString& id, QSize* size,
                                       const QSize& /*requestedSize*/)
{
    QImage out;
    {
        QMutexLocker lock(&m_mutex);
        if (id.startsWith(QLatin1String("wp"))) {
            out = m_wallpaperBlur;
        } else {
            const QString tail = id.section(QLatin1Char('/'), -1);
            bool ok = false;
            const int rid = tail.toInt(&ok);
            if (ok && m_regions.contains(rid))
                out = m_regions.value(rid);
        }
    }

    if (out.isNull()) {
        out = QImage(4, 4, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
    }
    if (size)
        *size = out.size();
    return out;
}
