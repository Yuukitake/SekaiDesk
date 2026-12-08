#pragma once
// WinPreviewProvider — QQuickImageProvider("winpreview") capturing live window
// snapshots via PrintWindow(PW_RENDERFULLCONTENT) with DWM frame cropping and
// an MRU fallback cache for minimized windows.

#include <QHash>
#include <QImage>
#include <QMutex>
#include <QQuickImageProvider>

class WinPreviewProvider : public QQuickImageProvider {
public:
    WinPreviewProvider();

    QImage requestImage(const QString& id, QSize* size,
                        const QSize& requestedSize) override;

private:
    QMutex m_cacheMutex;
    QHash<quintptr, QImage> m_cache;
    QList<quintptr> m_cacheOrder;
};
