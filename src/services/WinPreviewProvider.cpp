#include "WinPreviewProvider.h"

#include <QDir>
#include <QRect>
#include <algorithm>
#include <cstring>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#if !defined(_WIN32_WINNT) || (_WIN32_WINNT < 0x0600)
#undef _WIN32_WINNT
#define _WIN32_WINNT 0x0601
#endif
#include <windows.h>
#include <dwmapi.h>
#ifndef PW_RENDERFULLCONTENT
#define PW_RENDERFULLCONTENT 0x00000002
#endif
#endif

namespace {

QImage tinyPlaceholderImage()
{
    QImage img(2, 2, QImage::Format_ARGB32);
    img.fill(Qt::transparent);
    return img;
}

#ifdef Q_OS_WIN
bool hasVisibleContent(const QImage& img)
{
    if (img.isNull() || img.width() <= 0 || img.height() <= 0)
        return false;
    const int stepX = qMax(1, img.width() / 12);
    const int stepY = qMax(1, img.height() / 12);
    for (int y = stepY / 2; y < img.height(); y += stepY) {
        const QRgb* line = reinterpret_cast<const QRgb*>(img.constScanLine(y));
        for (int x = stepX / 2; x < img.width(); x += stepX) {
            if ((line[x] & 0x00FFFFFFu) != 0)
                return true;
        }
    }
    return false;
}

QImage captureWindowSnapshot(HWND hwnd)
{
    if (!hwnd || !IsWindow(hwnd) || !IsWindowVisible(hwnd) || IsIconic(hwnd))
        return {};

    RECT rcWin{};
    if (!GetWindowRect(hwnd, &rcWin))
        return {};

    const int winW = rcWin.right - rcWin.left;
    const int winH = rcWin.bottom - rcWin.top;
    if (winW < 8 || winH < 8 || winW > 8192 || winH > 8192)
        return {};

    HDC screenDc = GetDC(nullptr);
    if (!screenDc)
        return {};

    HDC memDc = CreateCompatibleDC(screenDc);
    if (!memDc) {
        ReleaseDC(nullptr, screenDc);
        return {};
    }

    BITMAPINFO bi{};
    bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth = winW;
    bi.bmiHeader.biHeight = -winH;
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    bi.bmiHeader.biCompression = BI_RGB;

    void* bits = nullptr;
    HBITMAP dib = CreateDIBSection(screenDc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (!dib || !bits) {
        if (dib)
            DeleteObject(dib);
        DeleteDC(memDc);
        ReleaseDC(nullptr, screenDc);
        return {};
    }

    const size_t bufBytes = static_cast<size_t>(winW) * static_cast<size_t>(winH) * 4U;
    std::memset(bits, 0, bufBytes);

    HGDIOBJ oldBmp = SelectObject(memDc, dib);
    BOOL printed = PrintWindow(hwnd, memDc, PW_RENDERFULLCONTENT);
    QImage rawView(reinterpret_cast<const uchar*>(bits), winW, winH, winW * 4, QImage::Format_RGB32);
    if (!printed || !hasVisibleContent(rawView)) {
        std::memset(bits, 0, bufBytes);
        printed = PrintWindow(hwnd, memDc, 0);
    }

    QImage captured;
    if (printed && hasVisibleContent(rawView)) {
        RECT rcFrame{};
        if (SUCCEEDED(DwmGetWindowAttribute(hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, &rcFrame, sizeof(rcFrame)))) {
            QRect crop(rcFrame.left - rcWin.left,
                       rcFrame.top - rcWin.top,
                       rcFrame.right - rcFrame.left,
                       rcFrame.bottom - rcFrame.top);
            crop = crop.intersected(QRect(0, 0, winW, winH));
            if (crop.width() >= 16 && crop.height() >= 16)
                captured = rawView.copy(crop);
        }
        if (captured.isNull())
            captured = rawView.copy();
    }

    SelectObject(memDc, oldBmp);
    DeleteObject(dib);
    DeleteDC(memDc);
    ReleaseDC(nullptr, screenDc);
    return captured;
}
#endif

} // namespace

WinPreviewProvider::WinPreviewProvider()
    : QQuickImageProvider(QQuickImageProvider::Image)
{
}

QImage WinPreviewProvider::requestImage(const QString& id, QSize* size,
                                        const QSize& requestedSize)
{
    QImage result;
#ifdef Q_OS_WIN
    const QString hwndPart = id.section(QLatin1Char('/'), 0, 0).trimmed();
    bool ok = false;
    const quintptr rawHwnd = static_cast<quintptr>(hwndPart.toULongLong(&ok));
    if (ok && rawHwnd != 0) {
        HWND hwnd = reinterpret_cast<HWND>(rawHwnd);
        if (IsWindow(hwnd)) {
            QImage snap = captureWindowSnapshot(hwnd);
            if (!snap.isNull()) {
                const int maxW = (requestedSize.width() > 32)
                    ? qBound(240, requestedSize.width(), 560)
                    : 520;
                const int maxH = (requestedSize.height() > 32)
                    ? qBound(160, requestedSize.height(), 380)
                    : 340;
                if (snap.width() > maxW || snap.height() > maxH) {
                    snap = snap.scaled(maxW, maxH, Qt::KeepAspectRatio, Qt::FastTransformation);
                }
                {
                    QMutexLocker lock(&m_cacheMutex);
                    m_cache.insert(rawHwnd, snap);
                    m_cacheOrder.removeAll(rawHwnd);
                    m_cacheOrder.prepend(rawHwnd);
                    while (m_cacheOrder.size() > 32) {
                        const quintptr drop = m_cacheOrder.takeLast();
                        m_cache.remove(drop);
                    }
                }
                result = snap;
            } else {
                QMutexLocker lock(&m_cacheMutex);
                if (m_cache.contains(rawHwnd))
                    result = m_cache.value(rawHwnd);
            }
        } else {
            QMutexLocker lock(&m_cacheMutex);
            m_cache.remove(rawHwnd);
            m_cacheOrder.removeAll(rawHwnd);
        }
    }
#else
    Q_UNUSED(id);
    Q_UNUSED(requestedSize);
#endif

    if (result.isNull())
        result = tinyPlaceholderImage();

    if (size)
        *size = result.size();
    return result;
}
