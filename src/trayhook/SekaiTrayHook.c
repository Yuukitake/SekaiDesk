#include "TrayHookProtocol.h"

#define WM_SEKAIDESK_UNHOOK (WM_APP + 1)
#define MAX_ICON_DIM        256U

#ifndef NIF_ICON
#define NIF_ICON 0x00000002U
#endif

_Static_assert(sizeof(SekaiPipeHeader) == 4, "SekaiPipeHeader size mismatch");
_Static_assert(sizeof(SekaiPipeCopyDataMsg) == 28, "SekaiPipeCopyDataMsg size mismatch");
_Static_assert(sizeof(SekaiNotifyIconData32) == 956, "SekaiNotifyIconData32 size mismatch");
_Static_assert(sizeof(SekaiShellTrayData) == 964, "SekaiShellTrayData size mismatch");

static volatile PVOID g_OldWndProc = NULL;
static HWND g_hTrayWnd = NULL;
static HANDLE g_hPipe = INVALID_HANDLE_VALUE;
static HMODULE g_hModule = NULL;
static CRITICAL_SECTION g_PipeCS;
static volatile LONG g_CSReady = 0;
static volatile LONG g_Initialized = 0;
static volatile LONG g_Detaching = 0;
static volatile LONG g_SafeToUnload = 0;
static volatile LONG g_ActiveCalls = 0;
static volatile LONG g_WatchdogRunning = 0;
static volatile LONG g_HookLogCalls = 0;
static volatile LONG g_CopyDataLogged = 0;
static volatile DWORD g_LastConnectErr = 0;

static void HookDiagLog(const char *msg)
{
    WCHAR tmpDir[MAX_PATH];
    DWORD len = GetTempPathW(MAX_PATH, tmpDir);
    if (len == 0 || len >= MAX_PATH - 32) {
        return;
    }
    WCHAR logPath[MAX_PATH];
    wsprintfW(logPath, L"%ssekai_trayhook.log", tmpDir);

    HANDLE hFile = CreateFileW(logPath, FILE_APPEND_DATA,
                               FILE_SHARE_READ | FILE_SHARE_WRITE,
                               NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (hFile == INVALID_HANDLE_VALUE) {
        return;
    }
    LARGE_INTEGER sz;
    if (GetFileSizeEx(hFile, &sz) && sz.QuadPart > 65536) {
        CloseHandle(hFile);
        hFile = CreateFileW(logPath, GENERIC_WRITE,
                            FILE_SHARE_READ | FILE_SHARE_WRITE,
                            NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
        if (hFile == INVALID_HANDLE_VALUE) {
            return;
        }
    }
    SYSTEMTIME st;
    GetLocalTime(&st);
    char line[384];
    int n = wsprintfA(line, "%02u:%02u:%02u.%03u [pid=%lu tid=%lu] %s\r\n",
                      (unsigned)st.wHour, (unsigned)st.wMinute,
                      (unsigned)st.wSecond, (unsigned)st.wMilliseconds,
                      (unsigned long)GetCurrentProcessId(),
                      (unsigned long)GetCurrentThreadId(),
                      msg ? msg : "(null)");
    if (n > 0) {
        DWORD written = 0;
        WriteFile(hFile, line, (DWORD)n, &written, NULL);
    }
    CloseHandle(hFile);
}

static BOOL IsExplorer(void)
{
    WCHAR path[MAX_PATH];
    DWORD len = GetModuleFileNameW(NULL, path, MAX_PATH);
    if (len == 0 || len >= MAX_PATH) {
        return FALSE;
    }

    WCHAR *lastSlash = NULL;
    for (WCHAR *p = path; *p != L'\0'; ++p) {
        if (*p == L'\\' || *p == L'/') {
            lastSlash = p;
        }
    }
    const WCHAR *base = lastSlash ? (lastSlash + 1) : path;
    return lstrcmpiW(base, L"explorer.exe") == 0;
}

static BOOL ExtractIconRGBA(HICON hIcon, BYTE **outRGBA, DWORD *outSize, DWORD *outW, DWORD *outH)
{
    if (!hIcon || !outRGBA || !outSize || !outW || !outH) {
        return FALSE;
    }
    *outRGBA = NULL;
    *outSize = 0;
    *outW = 0;
    *outH = 0;

    ICONINFO ii;
    ZeroMemory(&ii, sizeof(ii));
    if (!GetIconInfo(hIcon, &ii)) {
        return FALSE;
    }

    if (!ii.hbmColor) {
        if (ii.hbmMask) {
            DeleteObject(ii.hbmMask);
        }
        return FALSE;
    }

    BITMAP bm;
    ZeroMemory(&bm, sizeof(bm));
    if (GetObjectW(ii.hbmColor, sizeof(bm), &bm) == 0) {
        if (ii.hbmMask) {
            DeleteObject(ii.hbmMask);
        }
        DeleteObject(ii.hbmColor);
        return FALSE;
    }

    LONG rawH = bm.bmHeight < 0 ? -bm.bmHeight : bm.bmHeight;
    if (bm.bmWidth <= 0 || rawH <= 0 ||
        (DWORD)bm.bmWidth > MAX_ICON_DIM || (DWORD)rawH > MAX_ICON_DIM) {
        if (ii.hbmMask) {
            DeleteObject(ii.hbmMask);
        }
        DeleteObject(ii.hbmColor);
        return FALSE;
    }

    DWORD w = (DWORD)bm.bmWidth;
    DWORD h = (DWORD)rawH;
    DWORD pixelCount = w * h;
    DWORD dataSize = pixelCount * 4U;

    BYTE *rgba = (BYTE *)HeapAlloc(GetProcessHeap(), 0, dataSize);
    if (!rgba) {
        if (ii.hbmMask) {
            DeleteObject(ii.hbmMask);
        }
        DeleteObject(ii.hbmColor);
        return FALSE;
    }

    BITMAPINFOHEADER bi;
    ZeroMemory(&bi, sizeof(bi));
    bi.biSize = sizeof(bi);
    bi.biWidth = (LONG)w;
    bi.biHeight = -(LONG)h;
    bi.biPlanes = 1;
    bi.biBitCount = 32;
    bi.biCompression = BI_RGB;

    HDC hdc = CreateCompatibleDC(NULL);
    if (!hdc) {
        HeapFree(GetProcessHeap(), 0, rgba);
        if (ii.hbmMask) {
            DeleteObject(ii.hbmMask);
        }
        DeleteObject(ii.hbmColor);
        return FALSE;
    }

    BOOL ok = (GetDIBits(hdc, ii.hbmColor, 0, h, rgba, (BITMAPINFO *)&bi, DIB_RGB_COLORS) == (int)h);

    BOOL isMaskBased = TRUE;
    if (ok) {
        for (DWORD i = 0; i < pixelCount; ++i) {
            if (rgba[i * 4U + 3U] != 0) {
                isMaskBased = FALSE;
                break;
            }
        }
    }

    BYTE *maskBytes = NULL;
    BOOL maskOk = FALSE;
    if (ok && isMaskBased && ii.hbmMask) {
        maskBytes = (BYTE *)HeapAlloc(GetProcessHeap(), 0, dataSize);
        if (maskBytes) {
            maskOk = (GetDIBits(hdc, ii.hbmMask, 0, h, maskBytes, (BITMAPINFO *)&bi, DIB_RGB_COLORS) == (int)h);
        }
    }

    DeleteDC(hdc);

    if (ok) {
        for (DWORD i = 0; i < pixelCount; ++i) {
            BYTE b = rgba[i * 4U + 0U];
            BYTE g = rgba[i * 4U + 1U];
            BYTE r = rgba[i * 4U + 2U];
            BYTE a = rgba[i * 4U + 3U];
            if (isMaskBased) {
                if (maskOk && maskBytes) {
                    a = (maskBytes[i * 4U] == 255) ? 0 : 255;
                } else {
                    a = 255;
                }
            }
            rgba[i * 4U + 0U] = r;
            rgba[i * 4U + 1U] = g;
            rgba[i * 4U + 2U] = b;
            rgba[i * 4U + 3U] = a;
        }
        *outRGBA = rgba;
        *outSize = dataSize;
        *outW = w;
        *outH = h;
    } else {
        HeapFree(GetProcessHeap(), 0, rgba);
    }

    if (maskBytes) {
        HeapFree(GetProcessHeap(), 0, maskBytes);
    }
    if (ii.hbmMask) {
        DeleteObject(ii.hbmMask);
    }
    DeleteObject(ii.hbmColor);
    return ok;
}

static void InternalWriteToPipe(const void *buffer, DWORD totalSize)
{
    if (!buffer || totalSize == 0 || InterlockedCompareExchange(&g_CSReady, 0, 0) == 0) {
        return;
    }

    EnterCriticalSection(&g_PipeCS);
    if (g_hPipe != INVALID_HANDLE_VALUE) {
        OVERLAPPED ov;
        ZeroMemory(&ov, sizeof(ov));
        ov.hEvent = CreateEventW(NULL, TRUE, FALSE, NULL);
        if (ov.hEvent) {
            DWORD written = 0;
            if (!WriteFile(g_hPipe, buffer, totalSize, &written, &ov)) {
                DWORD err = GetLastError();
                if (err == ERROR_IO_PENDING) {
                    if (WaitForSingleObject(ov.hEvent, 50) != WAIT_OBJECT_0) {
                        CancelIo(g_hPipe);
                        DWORD unused = 0;
                        GetOverlappedResult(g_hPipe, &ov, &unused, TRUE);
                        CloseHandle(g_hPipe);
                        g_hPipe = INVALID_HANDLE_VALUE;
                    }
                } else {
                    CloseHandle(g_hPipe);
                    g_hPipe = INVALID_HANDLE_VALUE;
                }
            }
            CloseHandle(ov.hEvent);
        }
    }
    LeaveCriticalSection(&g_PipeCS);
}

static void SendReadyToPipe(void)
{
    SekaiPipeHeader hdr;
    hdr.type = SEKAI_TRAY_MSG_READY;
    InternalWriteToPipe(&hdr, (DWORD)sizeof(hdr));
}

static void SendCopyDataToPipe(PCOPYDATASTRUCT pcds)
{
    if (!pcds || !pcds->lpData || pcds->cbData < 32U || pcds->cbData > 65536U) {
        return;
    }

    SekaiShellTrayData st;
    ZeroMemory(&st, sizeof(st));
    DWORD inspectLen = pcds->cbData < (DWORD)sizeof(st) ? pcds->cbData : (DWORD)sizeof(st);
    CopyMemory(&st, pcds->lpData, inspectLen);

    BYTE *iconRGBA = NULL;
    DWORD iconSize = 0;
    DWORD iconW = 0;
    DWORD iconH = 0;

    if ((st.nid.uFlags & NIF_ICON) && st.nid.hIcon != 0) {
        HICON rawIcon = (HICON)(INT_PTR)(int32_t)st.nid.hIcon;
        HICON iconCopy = CopyIcon(rawIcon);
        if (iconCopy) {
            ExtractIconRGBA(iconCopy, &iconRGBA, &iconSize, &iconW, &iconH);
            DestroyIcon(iconCopy);
        }
    }

    SekaiPipeCopyDataMsg msg;
    ZeroMemory(&msg, sizeof(msg));
    msg.header.type = SEKAI_TRAY_MSG_COPYDATA;
    msg.dwData = (uint64_t)pcds->dwData;
    msg.cbData = (uint32_t)pcds->cbData;
    msg.iconWidth = (uint32_t)iconW;
    msg.iconHeight = (uint32_t)iconH;
    msg.iconDataSize = (uint32_t)iconSize;

    DWORD totalSize = (DWORD)sizeof(msg) + pcds->cbData + iconSize;
    BYTE *packet = (BYTE *)HeapAlloc(GetProcessHeap(), 0, totalSize);
    if (packet) {
        BYTE *cursor = packet;
        CopyMemory(cursor, &msg, sizeof(msg));
        cursor += sizeof(msg);
        CopyMemory(cursor, pcds->lpData, pcds->cbData);
        cursor += pcds->cbData;
        if (iconSize > 0 && iconRGBA) {
            CopyMemory(cursor, iconRGBA, iconSize);
        }
        InternalWriteToPipe(packet, totalSize);
        HeapFree(GetProcessHeap(), 0, packet);
    }

    if (iconRGBA) {
        HeapFree(GetProcessHeap(), 0, iconRGBA);
    }
}

static LRESULT CALLBACK ManualSubclassProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam)
{
    InterlockedIncrement(&g_ActiveCalls);
    LRESULT ret = 0;
    WNDPROC oldProc = (WNDPROC)InterlockedCompareExchangePointer(&g_OldWndProc, NULL, NULL);

    if (uMsg == WM_SEKAIDESK_UNHOOK) {
        if (oldProc && (WNDPROC)GetWindowLongPtrW(hWnd, GWLP_WNDPROC) == ManualSubclassProc) {
            SetWindowLongPtrW(hWnd, GWLP_WNDPROC, (LONG_PTR)oldProc);
            InterlockedExchangePointer(&g_OldWndProc, NULL);
            InterlockedExchange(&g_SafeToUnload, 1);
        } else if (!oldProc) {
            InterlockedExchange(&g_SafeToUnload, 1);
        }
        ret = 0;
        goto cleanup;
    }

    if (uMsg == WM_NCDESTROY) {
        if (oldProc && (WNDPROC)GetWindowLongPtrW(hWnd, GWLP_WNDPROC) == ManualSubclassProc) {
            SetWindowLongPtrW(hWnd, GWLP_WNDPROC, (LONG_PTR)oldProc);
            InterlockedExchangePointer(&g_OldWndProc, NULL);
            InterlockedExchange(&g_SafeToUnload, 1);
        }
        if (InterlockedCompareExchange(&g_CSReady, 0, 0) != 0) {
            EnterCriticalSection(&g_PipeCS);
            if (g_hPipe != INVALID_HANDLE_VALUE) {
                CloseHandle(g_hPipe);
                g_hPipe = INVALID_HANDLE_VALUE;
            }
            LeaveCriticalSection(&g_PipeCS);
        }
    }

    if (InterlockedCompareExchange(&g_Detaching, 0, 0) == 0 && uMsg == WM_COPYDATA) {
        PCOPYDATASTRUCT pcds = (PCOPYDATASTRUCT)lParam;
        if (pcds && pcds->dwData == 1 && pcds->lpData && pcds->cbData >= 32U && pcds->cbData <= 65536U) {
            BOOL pipeConnected = FALSE;
            if (InterlockedCompareExchange(&g_CSReady, 0, 0) != 0) {
                EnterCriticalSection(&g_PipeCS);
                pipeConnected = (g_hPipe != INVALID_HANDLE_VALUE);
                LeaveCriticalSection(&g_PipeCS);
            }
            if (InterlockedCompareExchange(&g_CopyDataLogged, 1, 0) == 0) {
                char msgBuf[128];
                wsprintfA(msgBuf, "First WM_COPYDATA seen (cbData=%lu, pipeConnected=%d)",
                          (unsigned long)pcds->cbData, (int)pipeConnected);
                HookDiagLog(msgBuf);
            }
            if (pipeConnected) {
                SendCopyDataToPipe(pcds);
            }
        }
    }

    if (oldProc && oldProc != ManualSubclassProc) {
        ret = CallWindowProcW(oldProc, hWnd, uMsg, wParam, lParam);
    } else {
        ret = DefWindowProcW(hWnd, uMsg, wParam, lParam);
    }

cleanup:
    InterlockedDecrement(&g_ActiveCalls);
    return ret;
}

static BOOL ConnectPipeOnce(void)
{
    HANDLE hPipe = CreateFileW(SEKAI_TRAY_PIPE_NAME, GENERIC_WRITE, 0, NULL,
                               OPEN_EXISTING, FILE_FLAG_OVERLAPPED, NULL);
    if (hPipe == INVALID_HANDLE_VALUE) {
        DWORD err = GetLastError();
        if ((DWORD)InterlockedExchange((volatile LONG *)&g_LastConnectErr, (LONG)err) != err) {
            char buf[96];
            wsprintfA(buf, "ConnectPipeOnce: CreateFileW failed (err=%lu)", (unsigned long)err);
            HookDiagLog(buf);
        }
        return FALSE;
    }
    InterlockedExchange((volatile LONG *)&g_LastConnectErr, 0);

    if (InterlockedCompareExchange(&g_CSReady, 0, 0) == 0) {
        HookDiagLog("ConnectPipeOnce: g_CSReady == 0");
        CloseHandle(hPipe);
        return FALSE;
    }

    EnterCriticalSection(&g_PipeCS);
    if (g_hPipe != INVALID_HANDLE_VALUE) {
        CloseHandle(g_hPipe);
        g_hPipe = INVALID_HANDLE_VALUE;
    }
    g_hPipe = hPipe;
    LeaveCriticalSection(&g_PipeCS);

    HookDiagLog("ConnectPipeOnce: pipe connected, sending READY");
    SendReadyToPipe();
    return TRUE;
}

static DWORD WINAPI WatchdogThread(LPVOID lpParam)
{
    HMODULE selfRef = (HMODULE)lpParam;
    InterlockedExchange(&g_WatchdogRunning, 1);
    HookDiagLog("WatchdogThread started");

    HANDLE hMutex = OpenMutexW(SYNCHRONIZE | MUTEX_MODIFY_STATE, FALSE, SEKAI_TRAY_WATCHDOG_MUTEX);
    if (hMutex == NULL) {
        char buf[96];
        wsprintfA(buf, "WatchdogThread: OpenMutexW failed (err=%lu)", (unsigned long)GetLastError());
        HookDiagLog(buf);
    } else {
        for (int attempt = 0; attempt < 40; ++attempt) {
            DWORD initWait = WaitForSingleObject(hMutex, 0);
            if (initWait != WAIT_TIMEOUT) {
                char buf[96];
                wsprintfA(buf, "WatchdogThread: initWait=%lu -> detach", (unsigned long)initWait);
                HookDiagLog(buf);
                if (initWait == WAIT_OBJECT_0 || initWait == WAIT_ABANDONED) {
                    ReleaseMutex(hMutex);
                }
                goto detach;
            }
            if (ConnectPipeOnce()) {
                break;
            }
            if (GetLastError() == ERROR_PIPE_BUSY) {
                WaitNamedPipeW(SEKAI_TRAY_PIPE_NAME, 50);
            } else {
                Sleep(50);
            }
        }

        for (;;) {
            DWORD waitRes = WaitForSingleObject(hMutex, 1000);
            if (waitRes == WAIT_OBJECT_0 || waitRes == WAIT_ABANDONED) {
                ReleaseMutex(hMutex);
                HookDiagLog("WatchdogThread: mutex released/abandoned -> detach");
                break;
            }
            if (waitRes != WAIT_TIMEOUT) {
                char buf[96];
                wsprintfA(buf, "WatchdogThread: WaitForSingleObject=%lu -> detach", (unsigned long)waitRes);
                HookDiagLog(buf);
                break;
            }
            if (!g_hTrayWnd || !IsWindow(g_hTrayWnd)) {
                HookDiagLog("WatchdogThread: g_hTrayWnd invalid -> detach");
                break;
            }
            BOOL needPipe = FALSE;
            if (InterlockedCompareExchange(&g_CSReady, 0, 0) != 0) {
                EnterCriticalSection(&g_PipeCS);
                needPipe = (g_hPipe == INVALID_HANDLE_VALUE);
                LeaveCriticalSection(&g_PipeCS);
            }
            if (needPipe) {
                ConnectPipeOnce();
            }
        }
    }

detach:
    if (hMutex != NULL) {
        CloseHandle(hMutex);
    }

    InterlockedExchange(&g_Detaching, 1);

    if (InterlockedCompareExchange(&g_CSReady, 0, 0) != 0) {
        EnterCriticalSection(&g_PipeCS);
        if (g_hPipe != INVALID_HANDLE_VALUE) {
            CloseHandle(g_hPipe);
            g_hPipe = INVALID_HANDLE_VALUE;
        }
        LeaveCriticalSection(&g_PipeCS);
    }

    if (g_hTrayWnd && IsWindow(g_hTrayWnd) &&
        InterlockedCompareExchangePointer(&g_OldWndProc, NULL, NULL) != NULL) {
        DWORD_PTR unhookRes = 0;
        SendMessageTimeoutW(g_hTrayWnd, WM_SEKAIDESK_UNHOOK, 0, 0,
                            SMTO_ABORTIFHUNG | SMTO_NORMAL, 2000, &unhookRes);
    } else {
        InterlockedExchange(&g_SafeToUnload, 1);
    }

    for (int i = 0; i < 100 && InterlockedCompareExchange(&g_ActiveCalls, 0, 0) > 0; ++i) {
        Sleep(20);
    }
    Sleep(100);

    InterlockedExchange(&g_WatchdogRunning, 0);
    if (selfRef &&
        InterlockedCompareExchange(&g_SafeToUnload, 0, 0) != 0 &&
        InterlockedCompareExchange(&g_ActiveCalls, 0, 0) == 0) {
        HookDiagLog("WatchdogThread: FreeLibraryAndExitThread");
        InterlockedExchange(&g_Initialized, 0);
        InterlockedExchange(&g_Detaching, 0);
        FreeLibraryAndExitThread(selfRef, 0);
    }
    HookDiagLog("WatchdogThread: exited without FreeLibraryAndExitThread (resetting state)");
    if (selfRef) {
        FreeLibrary(selfRef);
    }
    if (InterlockedCompareExchange(&g_SafeToUnload, 0, 0) != 0) {
        InterlockedExchange(&g_Initialized, 0);
    }
    InterlockedExchange(&g_Detaching, 0);
    return 0;
}

static void TryInstallTrayHook(const char *source)
{
    if (InterlockedCompareExchange(&g_HookLogCalls, 1, 0) == 0) {
        char buf[96];
        wsprintfA(buf, "TryInstallTrayHook first hit (%s)", source ? source : "?");
        HookDiagLog(buf);
    }
    if (InterlockedCompareExchange(&g_Detaching, 0, 0) != 0) {
        return;
    }
    if (InterlockedCompareExchange(&g_Initialized, 0, 0) != 0) {
        if (InterlockedCompareExchange(&g_Initialized, 0, 0) == 1 &&
            InterlockedCompareExchange(&g_WatchdogRunning, 0, 0) == 0 &&
            g_hTrayWnd && IsWindow(g_hTrayWnd)) {
            HookDiagLog("TryInstallTrayHook: respawning stopped WatchdogThread");
            HMODULE selfRef = NULL;
            if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
                                   (LPCWSTR)(ULONG_PTR)TryInstallTrayHook, &selfRef) && selfRef) {
                HANDLE hThread = CreateThread(NULL, 0, WatchdogThread, (LPVOID)selfRef, 0, NULL);
                if (!hThread) {
                    FreeLibrary(selfRef);
                } else {
                    CloseHandle(hThread);
                }
            }
        }
        return;
    }

    if (!IsExplorer()) {
        InterlockedExchange(&g_Initialized, -1);
        return;
    }

    const DWORD selfPid = GetCurrentProcessId();
    const DWORD selfTid = GetCurrentThreadId();
    HWND hTray = NULL;
    HWND candidate = NULL;
    while ((candidate = FindWindowExW(NULL, candidate, L"Shell_TrayWnd", NULL)) != NULL) {
        DWORD pid = 0;
        DWORD tid = GetWindowThreadProcessId(candidate, &pid);
        if (pid == selfPid && tid == selfTid) {
            hTray = candidate;
            break;
        }
    }

    // Do not require TrayNotifyWnd: Win11 22H2+/24H2 XAML taskbars may omit it
    // or defer creating legacy child containers while Shell_TrayWnd already routes
    // Shell_NotifyIcon WM_COPYDATA messages on this thread.
    if (!hTray || !IsWindow(hTray)) {
        return;
    }

    if (InterlockedCompareExchange(&g_Initialized, 1, 0) != 0) {
        return;
    }

    HMODULE selfRef = NULL;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
                            (LPCWSTR)(ULONG_PTR)TryInstallTrayHook, &selfRef) || !selfRef) {
        HookDiagLog("TryInstallTrayHook: GetModuleHandleExW failed");
        InterlockedExchange(&g_Initialized, 0);
        return;
    }

    WNDPROC expected = (WNDPROC)GetWindowLongPtrW(hTray, GWLP_WNDPROC);
    if (!expected || expected == ManualSubclassProc) {
        char buf[96];
        wsprintfA(buf, "TryInstallTrayHook: bad expected WndProc=%p", expected);
        HookDiagLog(buf);
        InterlockedExchange(&g_Initialized, 0);
        FreeLibrary(selfRef);
        return;
    }

    InterlockedExchangePointer(&g_OldWndProc, (PVOID)expected);
    WNDPROC actual = (WNDPROC)SetWindowLongPtrW(hTray, GWLP_WNDPROC, (LONG_PTR)ManualSubclassProc);
    if (!actual) {
        char buf[96];
        wsprintfA(buf, "TryInstallTrayHook: SetWindowLongPtrW failed (err=%lu)", (unsigned long)GetLastError());
        HookDiagLog(buf);
        InterlockedExchangePointer(&g_OldWndProc, NULL);
        InterlockedExchange(&g_Initialized, 0);
        FreeLibrary(selfRef);
        return;
    }

    if (actual != ManualSubclassProc && actual != expected) {
        InterlockedExchangePointer(&g_OldWndProc, (PVOID)actual);
    }
    g_hTrayWnd = hTray;
    InterlockedExchange(&g_SafeToUnload, 0);
    InterlockedExchange(&g_CopyDataLogged, 0);

    HookDiagLog("TryInstallTrayHook: subclassed Shell_TrayWnd, starting WatchdogThread");
    HANDLE hThread = CreateThread(NULL, 0, WatchdogThread, (LPVOID)selfRef, 0, NULL);
    if (!hThread) {
        char buf[96];
        wsprintfA(buf, "TryInstallTrayHook: CreateThread failed (err=%lu)", (unsigned long)GetLastError());
        HookDiagLog(buf);
        WNDPROC prevProc = (WNDPROC)InterlockedExchangePointer(&g_OldWndProc, NULL);
        if (prevProc && (WNDPROC)GetWindowLongPtrW(hTray, GWLP_WNDPROC) == ManualSubclassProc) {
            SetWindowLongPtrW(hTray, GWLP_WNDPROC, (LONG_PTR)prevProc);
        }
        g_hTrayWnd = NULL;
        InterlockedExchange(&g_Initialized, 0);
        FreeLibrary(selfRef);
    } else {
        CloseHandle(hThread);
    }
}

__declspec(dllexport)
LRESULT CALLBACK GetMsgProc(int nCode, WPARAM wParam, LPARAM lParam)
{
    TryInstallTrayHook("GetMsgProc");
    return CallNextHookEx(NULL, nCode, wParam, lParam);
}

__declspec(dllexport)
LRESULT CALLBACK CallWndProc(int nCode, WPARAM wParam, LPARAM lParam)
{
    TryInstallTrayHook("CallWndProc");
    return CallNextHookEx(NULL, nCode, wParam, lParam);
}

BOOL APIENTRY DllMain(HMODULE hModule, DWORD ul_reason_for_call, LPVOID lpReserved)
{
    if (ul_reason_for_call == DLL_PROCESS_ATTACH) {
        g_hModule = hModule;
        DisableThreadLibraryCalls(hModule);
        InitializeCriticalSection(&g_PipeCS);
        InterlockedExchange(&g_CSReady, 1);
        if (IsExplorer()) {
            HookDiagLog("DllMain: DLL_PROCESS_ATTACH inside explorer.exe");
        }
    } else if (ul_reason_for_call == DLL_PROCESS_DETACH) {
        if (lpReserved == NULL && InterlockedExchange(&g_CSReady, 0) == 1) {
            DeleteCriticalSection(&g_PipeCS);
        }
    }
    return TRUE;
}
