#pragma once
// DeskGlassProvider — QQuickImageProvider("deskglass") supplying pre-blurred,
// pixel-perfect rounded RGBA glass backdrops for menus and docks without
// relying on Win10 WCA_ACCENT_POLICY (which draws unclipped rectangular boxes).

#include <QHash>
#include <QImage>
#include <QList>
#include <QMutex>
#include <QQuickImageProvider>

class DeskGlassProvider : public QQuickImageProvider {
public:
    DeskGlassProvider();
    ~DeskGlassProvider() override;

    QImage requestImage(const QString& id, QSize* size,
                        const QSize& requestedSize) override;

    static int storeRegionCapture(const QImage& img);
    static int storeWallpaperBlur(const QImage& img);
    static QImage smoothBlur(const QImage& src, int passes = 2);

private:
    static DeskGlassProvider* s_instance;
    QMutex m_mutex;
    QHash<int, QImage> m_regions;
    QList<int> m_regionOrder;
    int m_nextRegionId = 1;
    QImage m_wallpaperBlur;
    int m_wallpaperRev = 0;
};
