#include "SystemControlService.h"
#include "DeskGlassProvider.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QHostAddress>
#include <QImage>
#include <QLinearGradient>
#include <QNetworkInterface>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QProcess>
#include <QScreen>
#include <QSet>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>
#include <QWindow>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#if !defined(_WIN32_WINNT) || (_WIN32_WINNT < 0x0600)
#undef _WIN32_WINNT
#define _WIN32_WINNT 0x0601
#endif
#include <winsock2.h>
#include <ws2ipdef.h>
#include <windows.h>
#include <iphlpapi.h>
#include <netioapi.h>
#include <commdlg.h>
#include <dxgi.h>
#include <shellapi.h>
#include <atomic>
#include <thread>

#ifndef MOD_NOREPEAT
#define MOD_NOREPEAT 0x4000
#endif

#ifndef EVENT_OBJECT_UNCLOAKED
#define EVENT_OBJECT_UNCLOAKED 0x8018
#endif

namespace {
constexpr int kQuickPanelHotkeyId = 0x534B;
constexpr int kSpotlightHotkeyId = 0x534C;
constexpr int kClipboardHotkeyId = 0x5343;
constexpr int kTaskbarToggleHotkeyId = 0x534D;
constexpr int kGameModeHotkeyId = 0x5347;
constexpr int kTerminalHotkeyId = 0x5352;
constexpr UINT kLlAltSpaceMsg = WM_APP + 0x51;
constexpr UINT kLlQuickPanelMsg = WM_APP + 0x52;
constexpr UINT kLlVolMuteMsg = WM_APP + 0x53;
constexpr UINT kLlVolDownMsg = WM_APP + 0x54;
constexpr UINT kLlVolUpMsg = WM_APP + 0x56;
constexpr UINT kLlAltTabStepMsg = WM_APP + 0x57;
constexpr UINT kLlAltTabCommitMsg = WM_APP + 0x58;
constexpr UINT kLlAltTabCancelMsg = WM_APP + 0x59;
constexpr UINT kLlDesktopRmbMsg = WM_APP + 0x5A;
constexpr UINT kHookSyncMsg = WM_APP + 0x5B;
constexpr UINT kLlAltTabCloseMsg = WM_APP + 0x5C;

std::atomic<HWND> s_hotkeyMsgHwnd{nullptr};
std::atomic<bool> s_customAltTabEnabled{false};
std::atomic<bool> s_altTabActive{false};
std::atomic<bool> s_altTabDown{false};
std::atomic<bool> s_customDesktopMenuEnabled{true};
std::atomic<bool> s_desktopRmbDown{false};
std::atomic<bool> s_kbdHookInstalled{false};
HWINEVENTHOOK s_osdWinEventHook = nullptr;
HWINEVENTHOOK s_osdUncloakHook = nullptr;
std::atomic<bool> s_suppressStockOsd{false};

// Owned exclusively by the dedicated Win32 low-level hook thread.
bool s_altSpaceDown = false;
bool s_ctrlAltADown = false;
bool s_volMuteDown = false;
bool s_volDownDown = false;
bool s_volUpDown = false;
HHOOK s_hookThreadKbd = nullptr;
HHOOK s_hookThreadMouse = nullptr;

bool isWin10StockOsdWindow(HWND hwnd)
{
    if (!hwnd || !IsWindow(hwnd))
        return false;

    wchar_t cls[64]{};
    if (GetClassNameW(hwnd, cls, 64) == 0 || wcscmp(cls, L"NativeHWNDHost") != 0)
        return false;

    if (GetWindowTextLengthW(hwnd) != 0)
        return false;

    const LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    if ((exStyle & WS_EX_TOOLWINDOW) == 0)
        return false;

    if (!FindWindowExW(hwnd, nullptr, L"DirectUIHWND", nullptr))
        return false;

    DWORD pid = 0;
    GetWindowThreadProcessId(hwnd, &pid);
    if (pid == 0 || pid == GetCurrentProcessId())
        return false;

    HANDLE hProc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!hProc)
        return false;

    wchar_t exePath[MAX_PATH]{};
    DWORD sz = MAX_PATH;
    bool isShellHost = false;
    if (QueryFullProcessImageNameW(hProc, 0, exePath, &sz)) {
        const wchar_t* base = wcsrchr(exePath, L'\\');
        const wchar_t* name = base ? base + 1 : exePath;
        isShellHost = (_wcsicmp(name, L"explorer.exe") == 0
                       || _wcsicmp(name, L"ShellExperienceHost.exe") == 0);
    }
    CloseHandle(hProc);
    return isShellHost;
}

void hideStockOsdTree(HWND hwnd)
{
    if (!hwnd || !IsWindow(hwnd))
        return;
    if (HWND child = FindWindowExW(hwnd, nullptr, L"DirectUIHWND", nullptr))
        ShowWindowAsync(child, SW_HIDE);
    ShowWindowAsync(hwnd, SW_HIDE);
}

BOOL CALLBACK hideExistingStockOsdProc(HWND hwnd, LPARAM)
{
    if (IsWindowVisible(hwnd) && isWin10StockOsdWindow(hwnd))
        hideStockOsdTree(hwnd);
    return TRUE;
}

void CALLBACK osdWinEventProc(HWINEVENTHOOK, DWORD event, HWND hwnd, LONG idObject,
                              LONG idChild, DWORD, DWORD)
{
    if (!s_suppressStockOsd.load(std::memory_order_relaxed)
        || (event != EVENT_OBJECT_SHOW && event != EVENT_OBJECT_UNCLOAKED)) {
        return;
    }
    if (idObject != OBJID_WINDOW || idChild != CHILDID_SELF || !hwnd || !IsWindow(hwnd))
        return;

    HWND target = hwnd;
    wchar_t cls[64]{};
    if (GetClassNameW(hwnd, cls, 64) > 0 && wcscmp(cls, L"DirectUIHWND") == 0) {
        HWND parent = GetParent(hwnd);
        if (parent)
            target = parent;
    }
    if (isWin10StockOsdWindow(target))
        hideStockOsdTree(target);
}

LRESULT CALLBACK lowLevelKeyboardProc(int nCode, WPARAM wParam, LPARAM lParam)
{
    if (nCode == HC_ACTION && lParam) {
        const auto* kb = reinterpret_cast<const KBDLLHOOKSTRUCT*>(lParam);
        const DWORD vk = kb->vkCode;
        const bool isTabOrAlt = (vk == VK_TAB || vk == VK_LMENU || vk == VK_RMENU || vk == VK_MENU
                                 || vk == VK_ESCAPE || vk == VK_LEFT || vk == VK_RIGHT
                                 || vk == VK_UP || vk == VK_DOWN || vk == VK_RETURN || vk == VK_DELETE);
        if (vk != VK_SPACE && vk != 'A' && vk != VK_VOLUME_UP
            && vk != VK_VOLUME_DOWN && vk != VK_VOLUME_MUTE && !isTabOrAlt) {
            return CallNextHookEx(nullptr, nCode, wParam, lParam);
        }
        if (!s_altTabActive.load(std::memory_order_relaxed)
            && (vk == VK_LMENU || vk == VK_RMENU || vk == VK_MENU
                || vk == VK_ESCAPE || vk == VK_LEFT || vk == VK_RIGHT
                || vk == VK_UP || vk == VK_DOWN || vk == VK_RETURN || vk == VK_DELETE)) {
            return CallNextHookEx(nullptr, nCode, wParam, lParam);
        }
        if ((kb->flags & LLKHF_INJECTED) == 0) {
            const bool isDown = (wParam == WM_KEYDOWN || wParam == WM_SYSKEYDOWN);
            const bool isUp = (wParam == WM_KEYUP || wParam == WM_SYSKEYUP);
            const bool altDown = ((kb->flags & LLKHF_ALTDOWN) != 0)
                                 || ((GetAsyncKeyState(VK_MENU) & 0x8000) != 0);
            const bool ctrlDown = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
            const bool shiftDown = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
            const bool winDown = ((GetAsyncKeyState(VK_LWIN) & 0x8000) != 0)
                                || ((GetAsyncKeyState(VK_RWIN) & 0x8000) != 0);
            HWND msgHwnd = s_hotkeyMsgHwnd.load(std::memory_order_acquire);

            if (vk == VK_TAB) {
                if (isUp && s_altTabDown.load(std::memory_order_relaxed)) {
                    s_altTabDown.store(false, std::memory_order_relaxed);
                    return 1;
                }
                if (isDown && s_customAltTabEnabled.load(std::memory_order_relaxed)
                    && altDown && !ctrlDown && !winDown) {
                    if (!s_altTabActive.load(std::memory_order_relaxed)) {
                        s_altTabActive.store(true, std::memory_order_relaxed);
                        INPUT in{};
                        in.type = INPUT_KEYBOARD;
                        in.ki.wVk = 0xFF;
                        in.ki.dwFlags = KEYEVENTF_KEYUP;
                        SendInput(1, &in, sizeof(INPUT));
                    }
                    s_altTabDown.store(true, std::memory_order_relaxed);
                    if (msgHwnd)
                        PostMessageW(msgHwnd, kLlAltTabStepMsg,
                                     shiftDown ? static_cast<WPARAM>(-1) : static_cast<WPARAM>(1), 0);
                    return 1;
                }
            } else if ((vk == VK_LMENU || vk == VK_RMENU || vk == VK_MENU)
                       && isUp && s_altTabActive.load(std::memory_order_relaxed)) {
                bool otherHeld = false;
                if (vk == VK_LMENU)
                    otherHeld = (GetAsyncKeyState(VK_RMENU) & 0x8000) != 0;
                else if (vk == VK_RMENU)
                    otherHeld = (GetAsyncKeyState(VK_LMENU) & 0x8000) != 0;
                if (!otherHeld) {
                    s_altTabActive.store(false, std::memory_order_relaxed);
                    s_altTabDown.store(false, std::memory_order_relaxed);
                    if (msgHwnd)
                        PostMessageW(msgHwnd, kLlAltTabCommitMsg, 0, 0);
                }
                return CallNextHookEx(nullptr, nCode, wParam, lParam);
            } else if (s_altTabActive.load(std::memory_order_relaxed) && isDown) {
                if (vk == VK_ESCAPE) {
                    s_altTabActive.store(false, std::memory_order_relaxed);
                    s_altTabDown.store(false, std::memory_order_relaxed);
                    if (msgHwnd)
                        PostMessageW(msgHwnd, kLlAltTabCancelMsg, 0, 0);
                    return 1;
                }
                if (vk == VK_LEFT || vk == VK_UP) {
                    if (msgHwnd)
                        PostMessageW(msgHwnd, kLlAltTabStepMsg, static_cast<WPARAM>(-1), 0);
                    return 1;
                }
                if (vk == VK_RIGHT || vk == VK_DOWN) {
                    if (msgHwnd)
                        PostMessageW(msgHwnd, kLlAltTabStepMsg, static_cast<WPARAM>(1), 0);
                    return 1;
                }
                if (vk == VK_RETURN) {
                    s_altTabActive.store(false, std::memory_order_relaxed);
                    s_altTabDown.store(false, std::memory_order_relaxed);
                    if (msgHwnd)
                        PostMessageW(msgHwnd, kLlAltTabCommitMsg, 0, 0);
                    return 1;
                }
                if (vk == VK_DELETE) {
                    if (msgHwnd)
                        PostMessageW(msgHwnd, kLlAltTabCloseMsg, 0, 0);
                    return 1;
                }
            } else if (isTabOrAlt) {
                return CallNextHookEx(nullptr, nCode, wParam, lParam);
            }

            if (kb->vkCode == VK_SPACE) {
                if (isUp && s_altSpaceDown) {
                    s_altSpaceDown = false;
                    return 1;
                }
                if (isDown && altDown && !ctrlDown && !shiftDown && !winDown) {
                    if (!s_altSpaceDown) {
                        s_altSpaceDown = true;
                        // Cancel pending Alt menu activation (SC_KEYMENU) on Alt release.
                        INPUT in{};
                        in.type = INPUT_KEYBOARD;
                        in.ki.wVk = 0xFF;
                        in.ki.dwFlags = KEYEVENTF_KEYUP;
                        SendInput(1, &in, sizeof(INPUT));
                        if (msgHwnd)
                            PostMessageW(msgHwnd, kLlAltSpaceMsg, 0, 0);
                    }
                    return 1;
                }
            } else if (kb->vkCode == 'A') {
                if (isUp && s_ctrlAltADown) {
                    s_ctrlAltADown = false;
                    return 1;
                }
                if (isDown && ctrlDown && altDown && !shiftDown && !winDown) {
                    if (!s_ctrlAltADown) {
                        s_ctrlAltADown = true;
                        if (msgHwnd)
                            PostMessageW(msgHwnd, kLlQuickPanelMsg, 0, 0);
                    }
                    return 1;
                }
            } else if (kb->vkCode == VK_VOLUME_UP) {
                if (isUp && s_volUpDown) {
                    s_volUpDown = false;
                    return 1;
                }
                if (isDown && s_suppressStockOsd.load(std::memory_order_relaxed) && msgHwnd) {
                    s_volUpDown = true;
                    PostMessageW(msgHwnd, kLlVolUpMsg, 0, 0);
                    return 1;
                }
            } else if (kb->vkCode == VK_VOLUME_DOWN) {
                if (isUp && s_volDownDown) {
                    s_volDownDown = false;
                    return 1;
                }
                if (isDown && s_suppressStockOsd.load(std::memory_order_relaxed) && msgHwnd) {
                    s_volDownDown = true;
                    PostMessageW(msgHwnd, kLlVolDownMsg, 0, 0);
                    return 1;
                }
            } else if (kb->vkCode == VK_VOLUME_MUTE) {
                if (isUp && s_volMuteDown) {
                    s_volMuteDown = false;
                    return 1;
                }
                if (isDown && s_suppressStockOsd.load(std::memory_order_relaxed) && msgHwnd) {
                    if (!s_volMuteDown) {
                        s_volMuteDown = true;
                        PostMessageW(msgHwnd, kLlVolMuteMsg, 0, 0);
                    }
                    return 1;
                }
            }
        }
    }
    return CallNextHookEx(nullptr, nCode, wParam, lParam);
}

struct RemoteLvHitTestInfo {
    POINT pt;
    UINT flags;
    int iItem;
    int iSubItem;
    int iGroup;
};

constexpr UINT kLvmHitTest = 0x1012;

bool isProcessExplorer(DWORD pid)
{
    if (pid == 0 || pid == GetCurrentProcessId())
        return false;
    HANDLE hProc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!hProc)
        return false;
    wchar_t exePath[MAX_PATH]{};
    DWORD sz = MAX_PATH;
    bool isExp = false;
    if (QueryFullProcessImageNameW(hProc, 0, exePath, &sz)) {
        const wchar_t* base = wcsrchr(exePath, L'\\');
        const wchar_t* name = base ? (base + 1) : exePath;
        isExp = (_wcsicmp(name, L"explorer.exe") == 0);
    }
    CloseHandle(hProc);
    return isExp;
}

bool isEmptyDesktopAtPoint(POINT pt)
{
    HWND hit = WindowFromPoint(pt);
    if (!hit || !IsWindow(hit))
        return false;

    DWORD pid = 0;
    GetWindowThreadProcessId(hit, &pid);
    if (pid == 0 || pid == GetCurrentProcessId())
        return false;

    wchar_t cls[64]{};
    if (GetClassNameW(hit, cls, 64) == 0)
        return false;

    if (wcscmp(cls, L"SysListView32") == 0) {
        HWND par = GetParent(hit);
        wchar_t pcls[64]{};
        if (!par || GetClassNameW(par, pcls, 64) == 0 || wcscmp(pcls, L"SHELLDLL_DefView") != 0)
            return false;

        HWND anc = GetAncestor(hit, GA_ROOT);
        wchar_t acls[64]{};
        if (!anc || GetClassNameW(anc, acls, 64) == 0
            || (wcscmp(acls, L"Progman") != 0 && wcscmp(acls, L"WorkerW") != 0)) {
            return false;
        }

        // Fast-path when desktop list view is empty (0 icons -> no OpenProcess/IPC needed).
        DWORD_PTR itemCount = 0;
        if (SendMessageTimeoutW(hit, 0x1004 /* LVM_GETITEMCOUNT */, 0, 0,
                                SMTO_ABORTIFHUNG, 25, &itemCount) != 0 && itemCount == 0) {
            return true;
        }

        POINT clientPt = pt;
        if (!ScreenToClient(hit, &clientPt))
            return false;

        HANDLE hProc = OpenProcess(PROCESS_VM_OPERATION | PROCESS_VM_WRITE | PROCESS_VM_READ, FALSE, pid);
        if (!hProc)
            return false;

        void* remote = VirtualAllocEx(hProc, nullptr, sizeof(RemoteLvHitTestInfo),
                                      MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
        if (!remote) {
            CloseHandle(hProc);
            return false;
        }

        RemoteLvHitTestInfo ht{};
        ht.pt = clientPt;
        ht.iItem = -1;
        SIZE_T written = 0;
        bool isEmptySpot = false;
        if (WriteProcessMemory(hProc, remote, &ht, sizeof(ht), &written)
            && written == sizeof(ht)) {
            DWORD_PTR hitRes = 0;
            if (SendMessageTimeoutW(hit, kLvmHitTest, 0, reinterpret_cast<LPARAM>(remote),
                                    SMTO_ABORTIFHUNG, 40, &hitRes) != 0) {
                const int itemIdx = static_cast<int>(static_cast<qintptr>(hitRes));
                isEmptySpot = (itemIdx < 0);
            }
        }
        VirtualFreeEx(hProc, remote, 0, MEM_RELEASE);
        CloseHandle(hProc);
        return isEmptySpot;
    }

    if (wcscmp(cls, L"SHELLDLL_DefView") == 0) {
        HWND anc = GetAncestor(hit, GA_ROOT);
        wchar_t acls[64]{};
        return anc && GetClassNameW(anc, acls, 64) > 0
            && (wcscmp(acls, L"Progman") == 0 || wcscmp(acls, L"WorkerW") == 0);
    }

    HWND anc = GetAncestor(hit, GA_ROOT);
    if (!anc)
        return false;
    wchar_t acls[64]{};
    if (GetClassNameW(anc, acls, 64) == 0)
        return false;

    if (wcscmp(acls, L"Progman") == 0)
        return true;

    if (wcscmp(acls, L"WorkerW") == 0) {
        if (FindWindowExW(anc, nullptr, L"SHELLDLL_DefView", nullptr) != nullptr)
            return true;
        DWORD ancPid = 0;
        GetWindowThreadProcessId(anc, &ancPid);
        if (isProcessExplorer(ancPid) && GetWindowTextLengthW(anc) == 0) {
            const LONG_PTR style = GetWindowLongPtrW(anc, GWL_STYLE);
            const LONG_PTR exStyle = GetWindowLongPtrW(anc, GWL_EXSTYLE);
            RECT rc{};
            if ((style & WS_CAPTION) == 0 && (exStyle & WS_EX_TOPMOST) == 0
                && GetWindowRect(anc, &rc)
                && (rc.right - rc.left) >= 640 && (rc.bottom - rc.top) >= 480) {
                return true;
            }
        }
    }
    return false;
}

LRESULT CALLBACK lowLevelMouseProc(int nCode, WPARAM wParam, LPARAM lParam)
{
    if (nCode != HC_ACTION || !lParam || !s_customDesktopMenuEnabled.load(std::memory_order_relaxed))
        return CallNextHookEx(nullptr, nCode, wParam, lParam);

    // Fast-path WM_MOUSEMOVE & all non-RMB messages in nanoseconds.
    if (wParam != WM_RBUTTONDOWN && wParam != WM_RBUTTONUP)
        return CallNextHookEx(nullptr, nCode, wParam, lParam);

    const auto* ms = reinterpret_cast<const MSLLHOOKSTRUCT*>(lParam);
    if ((ms->flags & LLMHF_INJECTED) == 0) {
        if (wParam == WM_RBUTTONDOWN) {
            s_desktopRmbDown.store(false, std::memory_order_relaxed);
            const bool shiftDown = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
            if (!shiftDown && isEmptyDesktopAtPoint(ms->pt)) {
                s_desktopRmbDown.store(true, std::memory_order_relaxed);
                return 1;
            }
        } else if (wParam == WM_RBUTTONUP && s_desktopRmbDown.exchange(false, std::memory_order_relaxed)) {
            if (HWND msgHwnd = s_hotkeyMsgHwnd.load(std::memory_order_acquire)) {
                PostMessageW(msgHwnd, kLlDesktopRmbMsg,
                             static_cast<WPARAM>(static_cast<qintptr>(ms->pt.x)),
                             static_cast<LPARAM>(ms->pt.y));
            }
            return 1;
        }
    }
    return CallNextHookEx(nullptr, nCode, wParam, lParam);
}

void applyHooksOnDedicatedThread(bool wantKbd, bool wantMouse)
{
    if (wantKbd && !s_hookThreadKbd) {
        s_hookThreadKbd = SetWindowsHookExW(WH_KEYBOARD_LL, lowLevelKeyboardProc,
                                            GetModuleHandleW(nullptr), 0);
        s_kbdHookInstalled.store(s_hookThreadKbd != nullptr, std::memory_order_release);
        qInfo("SystemControlService: WH_KEYBOARD_LL hook (Alt+Space, Alt+Tab, Ctrl+Alt+A) %s [hook-thread]",
              s_hookThreadKbd ? "installed" : "failed");
    } else if (!wantKbd && s_hookThreadKbd) {
        UnhookWindowsHookEx(s_hookThreadKbd);
        s_hookThreadKbd = nullptr;
        s_kbdHookInstalled.store(false, std::memory_order_release);
        s_altSpaceDown = false;
        s_ctrlAltADown = false;
        s_volUpDown = false;
        s_volDownDown = false;
        s_volMuteDown = false;
        s_altTabActive.store(false, std::memory_order_relaxed);
        s_altTabDown.store(false, std::memory_order_relaxed);
    }

    if (wantMouse && !s_hookThreadMouse) {
        s_hookThreadMouse = SetWindowsHookExW(WH_MOUSE_LL, lowLevelMouseProc,
                                              GetModuleHandleW(nullptr), 0);
        qInfo("SystemControlService: WH_MOUSE_LL desktop hook %s [hook-thread]",
              s_hookThreadMouse ? "installed" : "failed");
    } else if (!wantMouse && s_hookThreadMouse) {
        UnhookWindowsHookEx(s_hookThreadMouse);
        s_hookThreadMouse = nullptr;
        s_desktopRmbDown.store(false, std::memory_order_relaxed);
    }
}

bool enableShutdownPrivilege()
{
    HANDLE hToken = nullptr;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, &hToken))
        return false;
    LUID luid{};
    bool ok = false;
    if (LookupPrivilegeValueW(nullptr, SE_SHUTDOWN_NAME, &luid)) {
        TOKEN_PRIVILEGES tp{};
        tp.PrivilegeCount = 1;
        tp.Privileges[0].Luid = luid;
        tp.Privileges[0].Attributes = SE_PRIVILEGE_ENABLED;
        ok = (AdjustTokenPrivileges(hToken, FALSE, &tp, sizeof(tp), nullptr, nullptr) != FALSE)
             && (GetLastError() == ERROR_SUCCESS);
    }
    CloseHandle(hToken);
    return ok;
}

struct PhysicalMonitor {
    HANDLE hPhysicalMonitor;
    WCHAR szPhysicalMonitorDescription[128];
};

using FnGetNumPhys = BOOL(WINAPI*)(HMONITOR, LPDWORD);
using FnGetPhys = BOOL(WINAPI*)(HMONITOR, DWORD, PhysicalMonitor*);
using FnDestroyPhys = BOOL(WINAPI*)(DWORD, PhysicalMonitor*);
using FnGetBright = BOOL(WINAPI*)(HANDLE, LPDWORD, LPDWORD, LPDWORD);
using FnSetBright = BOOL(WINAPI*)(HANDLE, DWORD);

struct Dxva2Api {
    HMODULE mod = nullptr;
    FnGetNumPhys getNum = nullptr;
    FnGetPhys getPhys = nullptr;
    FnDestroyPhys destroyPhys = nullptr;
    FnGetBright getBright = nullptr;
    FnSetBright setBright = nullptr;

    static const Dxva2Api& instance()
    {
        static Dxva2Api api = []() {
            Dxva2Api a;
            a.mod = LoadLibraryW(L"dxva2.dll");
            if (a.mod) {
                a.getNum = reinterpret_cast<FnGetNumPhys>(
                    GetProcAddress(a.mod, "GetNumberOfPhysicalMonitorsFromHMONITOR"));
                a.getPhys = reinterpret_cast<FnGetPhys>(
                    GetProcAddress(a.mod, "GetPhysicalMonitorsFromHMONITOR"));
                a.destroyPhys = reinterpret_cast<FnDestroyPhys>(
                    GetProcAddress(a.mod, "DestroyPhysicalMonitors"));
                a.getBright = reinterpret_cast<FnGetBright>(
                    GetProcAddress(a.mod, "GetMonitorBrightness"));
                a.setBright = reinterpret_cast<FnSetBright>(
                    GetProcAddress(a.mod, "SetMonitorBrightness"));
            }
            return a;
        }();
        return api;
    }

    bool valid() const
    {
        return getNum && getPhys && destroyPhys && getBright && setBright;
    }
};

bool queryAndMigrateStartupTask(const QString& curExe);
} // namespace
#endif

SystemControlService::SystemControlService(QObject* parent)
    : QObject(parent)
{
#ifdef Q_OS_WIN
    m_startupTimer.start();
    if (QCoreApplication::instance())
        QCoreApplication::instance()->installNativeEventFilter(this);

    HWND msgHwnd = CreateWindowExW(0, L"STATIC", L"SekaiDeskHotkeyMsg", 0,
                                   0, 0, 0, 0, HWND_MESSAGE, nullptr,
                                   GetModuleHandleW(nullptr), nullptr);
    m_hotkeyMsgHwnd = msgHwnd;
    s_hotkeyMsgHwnd.store(msgHwnd, std::memory_order_release);

    startHookThread();

    m_hotkeyRetryTimer.setInterval(5000);
    connect(&m_hotkeyRetryTimer, &QTimer::timeout, this, &SystemControlService::registerHotkeys);
    registerHotkeys();

    m_altTabRevealTimer.setSingleShot(true);
    m_altTabRevealTimer.setInterval(80);
    connect(&m_altTabRevealTimer, &QTimer::timeout, this, [this]() {
        if (m_destroyed.load(std::memory_order_acquire) || !m_altTabUiPending || m_altTabUiRevealed)
            return;
        m_altTabUiPending = false;
        m_altTabUiRevealed = true;
        emit altTabStepRequested(m_altTabPendingDelta);
    });

    m_netSpeedTimer.setInterval(1000);
    connect(&m_netSpeedTimer, &QTimer::timeout, this, &SystemControlService::sampleNetSpeed);

    // Keep synchronous boot instant: only read registry/network synchronously;
    // defer DDC/CI monitor queries and schtasks startup verification cleanly.
    readDarkMode();
    readNetwork();
    QTimer::singleShot(180, this, [this]() {
        if (m_destroyed.load(std::memory_order_acquire))
            return;
        readBrightness();
        emit stateChanged();
    });
    const QString curExe = QDir::toNativeSeparators(QCoreApplication::applicationFilePath());
    m_startupCheckThread = std::thread([this, curExe]() {
        // Offload synchronous schtasks.exe /Query check off main GUI startup thread.
        const bool enabled = queryAndMigrateStartupTask(curExe);
        if (m_destroyed.load(std::memory_order_acquire))
            return;
        QMetaObject::invokeMethod(this, [this, enabled]() {
            if (m_destroyed.load(std::memory_order_acquire))
                return;
            m_startupChecked = true;
            if (m_launchAtStartup != enabled) {
                m_launchAtStartup = enabled;
                emit launchAtStartupChanged();
            }
        }, Qt::QueuedConnection);
    });
#endif
}

SystemControlService::~SystemControlService()
{
#ifdef Q_OS_WIN
    m_destroyed.store(true, std::memory_order_release);
    applyStockOsdSuppression(false);
    m_suppressStockOsd = false;
    m_netSpeedTimer.stop();
    if (m_keepAwake) {
        SetThreadExecutionState(ES_CONTINUOUS);
        m_keepAwake = false;
    }
    m_hotkeyRetryTimer.stop();
    m_altTabRevealTimer.stop();
    m_altTabUiPending = false;
    m_altTabUiRevealed = false;
    stopHookThread();
    if (m_startupCheckThread.joinable())
        m_startupCheckThread.join();
    s_hotkeyMsgHwnd.store(nullptr, std::memory_order_release);
    s_altTabActive.store(false, std::memory_order_relaxed);
    s_altTabDown.store(false, std::memory_order_relaxed);
    s_desktopRmbDown.store(false, std::memory_order_relaxed);
    HWND msgHwnd = static_cast<HWND>(m_hotkeyMsgHwnd);
    if (m_hotkeyRegistered)
        UnregisterHotKey(msgHwnd, kQuickPanelHotkeyId);
    if (m_spotlightHotkeyRegistered)
        UnregisterHotKey(msgHwnd, kSpotlightHotkeyId);
    if (m_clipboardHotkeyRegistered)
        UnregisterHotKey(msgHwnd, kClipboardHotkeyId);
    if (m_taskbarHotkeyRegistered)
        UnregisterHotKey(msgHwnd, kTaskbarToggleHotkeyId);
    if (m_gameModeHotkeyRegistered)
        UnregisterHotKey(msgHwnd, kGameModeHotkeyId);
    if (m_terminalHotkeyRegistered)
        UnregisterHotKey(msgHwnd, kTerminalHotkeyId);
    if (msgHwnd) {
        DestroyWindow(msgHwnd);
        m_hotkeyMsgHwnd = nullptr;
    }
    if (QCoreApplication::instance())
        QCoreApplication::instance()->removeNativeEventFilter(this);
#endif
}

void SystemControlService::registerHotkeys()
{
#ifdef Q_OS_WIN
    HWND msgHwnd = static_cast<HWND>(m_hotkeyMsgHwnd);
    if (!m_hotkeyRegistered) {
        m_hotkeyRegistered = (RegisterHotKey(msgHwnd, kQuickPanelHotkeyId,
                                             MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'A') != FALSE);
        qInfo("SystemControlService: RegisterHotKey Ctrl+Alt+A %s",
              m_hotkeyRegistered ? "ok" : "pending");
    }
    if (!m_clipboardHotkeyRegistered) {
        m_clipboardHotkeyRegistered = (RegisterHotKey(msgHwnd, kClipboardHotkeyId,
                                                      MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'V') != FALSE);
        qInfo("SystemControlService: RegisterHotKey Ctrl+Alt+V %s",
              m_clipboardHotkeyRegistered ? "ok" : "pending");
    }
    if (!m_taskbarHotkeyRegistered) {
        m_taskbarHotkeyRegistered = (RegisterHotKey(msgHwnd, kTaskbarToggleHotkeyId,
                                                    MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'T') != FALSE);
        qInfo("SystemControlService: RegisterHotKey Ctrl+Alt+T %s",
              m_taskbarHotkeyRegistered ? "ok" : "pending");
    }
    if (!m_gameModeHotkeyRegistered) {
        m_gameModeHotkeyRegistered = (RegisterHotKey(msgHwnd, kGameModeHotkeyId,
                                                     MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'G') != FALSE);
        qInfo("SystemControlService: RegisterHotKey Ctrl+Alt+G %s",
              m_gameModeHotkeyRegistered ? "ok" : "pending");
    }
    if (!m_terminalHotkeyRegistered) {
        m_terminalHotkeyRegistered = (RegisterHotKey(msgHwnd, kTerminalHotkeyId,
                                                     MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, VK_RETURN) != FALSE);
        qInfo("SystemControlService: RegisterHotKey Ctrl+Alt+Enter %s",
              m_terminalHotkeyRegistered ? "ok" : "pending");
    }
    const bool kbdActive = s_kbdHookInstalled.load(std::memory_order_acquire);
    if (!kbdActive && !m_spotlightHotkeyRegistered) {
        m_spotlightHotkeyRegistered = (RegisterHotKey(msgHwnd, kSpotlightHotkeyId,
                                                      MOD_ALT | MOD_NOREPEAT, VK_SPACE) != FALSE);
    }

    const bool needRetry = !m_hotkeyRegistered || !m_clipboardHotkeyRegistered
                           || !m_taskbarHotkeyRegistered || !m_gameModeHotkeyRegistered
                           || !m_terminalHotkeyRegistered
                           || (!kbdActive && !m_spotlightHotkeyRegistered);
    if (needRetry && !m_paused && !m_hotkeyRetryTimer.isActive())
        m_hotkeyRetryTimer.start();
    else if (!needRetry && m_hotkeyRetryTimer.isActive())
        m_hotkeyRetryTimer.stop();
    m_altTabRevealTimer.stop();
    m_altTabUiPending = false;
    m_altTabUiRevealed = false;
#endif
}

void SystemControlService::startHookThread()
{
#ifdef Q_OS_WIN
    if (m_hookThread.joinable())
        return;
    m_hookThreadStopping.store(false, std::memory_order_release);
    HANDLE readyEvt = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    m_hookReadyEvent = readyEvt;
    const bool initMouse = m_customDesktopMenuEnabled && !m_paused;

    m_hookThread = std::thread([this, readyEvt, initMouse]() {
        // Dedicated highest-priority Win32 message thread isolates WH_MOUSE_LL /
        // WH_KEYBOARD_LL from QML layout, D3D11 rendering, and polling timers.
        SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
        MSG msg{};
        PeekMessageW(&msg, nullptr, WM_USER, WM_USER, PM_NOREMOVE);
        m_hookThreadId = GetCurrentThreadId();
        applyHooksOnDedicatedThread(!m_hookThreadStopping.load(std::memory_order_acquire), initMouse);
        if (readyEvt)
            SetEvent(readyEvt);

        BOOL ret = 0;
        while ((ret = GetMessageW(&msg, nullptr, 0, 0)) > 0) {
            if (msg.message == kHookSyncMsg && msg.hwnd == nullptr) {
                const bool wantKbd = (msg.wParam != 0);
                const bool wantMouse = (msg.lParam != 0);
                applyHooksOnDedicatedThread(wantKbd, wantMouse);
                continue;
            }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }

        applyHooksOnDedicatedThread(false, false);
    });

    if (readyEvt) {
        WaitForSingleObject(readyEvt, 500);
        CloseHandle(readyEvt);
        m_hookReadyEvent = nullptr;
    }
#endif
}

void SystemControlService::stopHookThread()
{
#ifdef Q_OS_WIN
    m_hookThreadStopping.store(true, std::memory_order_release);
    if (m_hookThreadId != 0)
        PostThreadMessageW(m_hookThreadId, WM_QUIT, 0, 0);
    if (m_hookThread.joinable())
        m_hookThread.join();
    m_hookThreadId = 0;
#endif
}

void SystemControlService::postHookSync()
{
#ifdef Q_OS_WIN
    if (m_hookThreadId == 0)
        return;
    const bool wantKbd = !m_paused;
    const bool wantMouse = m_customDesktopMenuEnabled && !m_paused;
    PostThreadMessageW(m_hookThreadId, kHookSyncMsg,
                       wantKbd ? 1 : 0, wantMouse ? 1 : 0);
#endif
}

void SystemControlService::setPaused(bool paused)
{
    m_paused = paused;
#ifdef Q_OS_WIN
    HWND msgHwnd = static_cast<HWND>(m_hotkeyMsgHwnd);
    if (paused) {
        m_netSpeedTimer.stop();
        m_hotkeyRetryTimer.stop();
    m_altTabRevealTimer.stop();
    m_altTabUiPending = false;
    m_altTabUiRevealed = false;
        postHookSync();
        if (s_altTabActive.exchange(false, std::memory_order_relaxed)) {
            s_altTabDown.store(false, std::memory_order_relaxed);
            emit altTabCancelRequested();
        }
        s_desktopRmbDown.store(false, std::memory_order_relaxed);
        applyStockOsdSuppression(false);
        if (msgHwnd && !m_spotlightHotkeyRegistered) {
            m_spotlightHotkeyRegistered = (RegisterHotKey(msgHwnd, kSpotlightHotkeyId,
                                                          MOD_ALT | MOD_NOREPEAT, VK_SPACE) != FALSE);
            qInfo("SystemControlService: RegisterHotKey Alt+Space (game-safe) %s",
                  m_spotlightHotkeyRegistered ? "ok" : "failed");
        }
    } else {
        if (m_netSpeedActive) {
            m_hasNetBaseline = false;
            m_netSpeedTimer.start();
        }
        applyStockOsdSuppression(m_suppressStockOsd);
        if (m_spotlightHotkeyRegistered && msgHwnd) {
            UnregisterHotKey(msgHwnd, kSpotlightHotkeyId);
            m_spotlightHotkeyRegistered = false;
        }
        postHookSync();
        registerHotkeys();
    }
#endif
}

void SystemControlService::syncMouseHook()
{
#ifdef Q_OS_WIN
    if (!m_customDesktopMenuEnabled || m_paused)
        s_desktopRmbDown.store(false, std::memory_order_relaxed);
    postHookSync();
#endif
}

void SystemControlService::setCustomAltTabEnabled(bool on)
{
    if (m_customAltTabEnabled == on)
        return;
    m_customAltTabEnabled = on;
#ifdef Q_OS_WIN
    s_customAltTabEnabled.store(on, std::memory_order_relaxed);
    if (!on && s_altTabActive.exchange(false, std::memory_order_relaxed)) {
        s_altTabDown.store(false, std::memory_order_relaxed);
        m_altTabRevealTimer.stop();
        m_altTabUiPending = false;
        m_altTabUiRevealed = false;
        emit altTabCancelRequested();
    }
#endif
    emit customAltTabEnabledChanged();
}

void SystemControlService::setCustomDesktopMenuEnabled(bool on)
{
    if (m_customDesktopMenuEnabled == on)
        return;
    m_customDesktopMenuEnabled = on;
#ifdef Q_OS_WIN
    s_customDesktopMenuEnabled.store(on, std::memory_order_relaxed);
    syncMouseHook();
#endif
    emit customDesktopMenuEnabledChanged();
}

void SystemControlService::notifyAltTabClosed()
{
#ifdef Q_OS_WIN
    s_altTabActive.store(false, std::memory_order_relaxed);
    s_altTabDown.store(false, std::memory_order_relaxed);
    m_altTabRevealTimer.stop();
    m_altTabUiPending = false;
    m_altTabUiRevealed = false;
#endif
}

void SystemControlService::openNativeDesktopMenu(int logicalX, int logicalY)
{
#ifdef Q_OS_WIN
    int physX = m_lastDesktopPhysX;
    int physY = m_lastDesktopPhysY;
    if (!m_hasLastDesktopPhys || logicalX >= 0) {
        const HMONITOR priMon = MonitorFromPoint(POINT{ 0, 0 }, MONITOR_DEFAULTTOPRIMARY);
        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (GetMonitorInfoW(priMon, &mi)) {
            QScreen* pri = QGuiApplication::primaryScreen();
            const qreal dpr = (pri && pri->devicePixelRatio() > 0.0) ? pri->devicePixelRatio() : 1.0;
            if (logicalX >= 0 || !m_hasLastDesktopPhys) {
                physX = mi.rcMonitor.left + qRound(logicalX * dpr);
                physY = mi.rcMonitor.top + qRound(logicalY * dpr);
            }
        }
    }
    QTimer::singleShot(120, this, [physX, physY]() {
        AllowSetForegroundWindow(ASFW_ANY);
        HWND defView = nullptr;
        if (HWND progman = FindWindowW(L"Progman", nullptr))
            defView = FindWindowExW(progman, nullptr, L"SHELLDLL_DefView", nullptr);
        if (!defView) {
            HWND worker = nullptr;
            while ((worker = FindWindowExW(nullptr, worker, L"WorkerW", nullptr)) != nullptr) {
                defView = FindWindowExW(worker, nullptr, L"SHELLDLL_DefView", nullptr);
                if (defView)
                    break;
            }
        }
        if (defView) {
            SetForegroundWindow(defView);
            if (HWND lv = FindWindowExW(defView, nullptr, L"SysListView32", nullptr)) {
                if (IsWindowVisible(lv))
                    SetFocus(lv);
            }
        }
        SetCursorPos(physX, physY);
        INPUT inputs[2]{};
        inputs[0].type = INPUT_MOUSE;
        inputs[0].mi.dwFlags = MOUSEEVENTF_RIGHTDOWN;
        inputs[1].type = INPUT_MOUSE;
        inputs[1].mi.dwFlags = MOUSEEVENTF_RIGHTUP;
        SendInput(2, inputs, sizeof(INPUT));
    });
#else
    Q_UNUSED(logicalX);
    Q_UNUSED(logicalY);
#endif
}

namespace {
#ifdef Q_OS_WIN
QString findInstalledAppxFamily(const QString& prefix)
{
    const QString localAppData = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    if (!localAppData.isEmpty()) {
        QDir pkgDir(localAppData + QStringLiteral("/Packages"));
        const QStringList entries = pkgDir.entryList({ prefix + QStringLiteral("*") }, QDir::Dirs | QDir::NoDotAndDotDot);
        if (!entries.isEmpty())
            return entries.first();
    }
    HKEY hKey = nullptr;
    if (RegOpenKeyExW(HKEY_CURRENT_USER,
                      L"Software\\Classes\\Local Settings\\Software\\Microsoft\\Windows\\CurrentVersion\\AppModel\\Repository\\Packages",
                      0, KEY_READ, &hKey) == ERROR_SUCCESS) {
        wchar_t nameBuf[512]{};
        for (DWORD idx = 0; ; ++idx) {
            DWORD nameLen = 512;
            const LONG rc = RegEnumKeyExW(hKey, idx, nameBuf, &nameLen, nullptr, nullptr, nullptr, nullptr);
            if (rc != ERROR_SUCCESS)
                break;
            const QString pkgFull = QString::fromWCharArray(nameBuf, static_cast<int>(nameLen));
            if (pkgFull.startsWith(prefix, Qt::CaseInsensitive)) {
                // Convert PackageFullName (<Name>_<Ver>_<Arch>_<Res>_<PublisherId>) -> <Name>_<PublisherId>
                const int firstUs = pkgFull.indexOf(QLatin1Char('_'));
                const int lastUs = pkgFull.lastIndexOf(QLatin1Char('_'));
                if (firstUs > 0 && lastUs > firstUs) {
                    RegCloseKey(hKey);
                    return pkgFull.left(firstUs) + QLatin1Char('_') + pkgFull.mid(lastUs + 1);
                }
            }
        }
        RegCloseKey(hKey);
    }
    return {};
}

QString readClsidInProcDir(const wchar_t* clsidPath)
{
    HKEY hKey = nullptr;
    if (RegOpenKeyExW(HKEY_CLASSES_ROOT, clsidPath, 0, KEY_READ, &hKey) != ERROR_SUCCESS)
        return {};
    wchar_t buf[1024]{};
    DWORD sz = sizeof(buf);
    const LONG rc = RegQueryValueExW(hKey, nullptr, nullptr, nullptr, reinterpret_cast<LPBYTE>(buf), &sz);
    RegCloseKey(hKey);
    if (rc != ERROR_SUCCESS)
        return {};
    wchar_t expanded[1024]{};
    ExpandEnvironmentStringsW(buf, expanded, 1024);
    return QFileInfo(QString::fromWCharArray(expanded)).absolutePath();
}
#endif
} // namespace

void SystemControlService::ensureGpuControlPanelDetected()
{
    if (m_gpuProbeDone)
        return;
    m_gpuProbeDone = true;
#ifdef Q_OS_WIN
    bool hasNvidia = false;
    bool hasAmd = false;
    bool hasIntel = false;

    if (HMODULE dxgiMod = LoadLibraryW(L"dxgi.dll")) {
        using PfnCreateDXGIFactory1 = HRESULT(WINAPI*)(REFIID, void**);
        const auto pCreate = reinterpret_cast<PfnCreateDXGIFactory1>(GetProcAddress(dxgiMod, "CreateDXGIFactory1"));
        if (pCreate) {
            static const GUID kIidDXGIFactory1 = {
                0x770aae78, 0xf26f, 0x4dba, { 0xa8, 0x29, 0x25, 0x3c, 0x83, 0xd1, 0xb3, 0x87 }
            };
            IDXGIFactory1* factory = nullptr;
            if (SUCCEEDED(pCreate(kIidDXGIFactory1, reinterpret_cast<void**>(&factory))) && factory) {
                for (UINT i = 0; ; ++i) {
                    IDXGIAdapter1* adp = nullptr;
                    if (factory->EnumAdapters1(i, &adp) == DXGI_ERROR_NOT_FOUND)
                        break;
                    if (adp) {
                        DXGI_ADAPTER_DESC1 desc{};
                        if (SUCCEEDED(adp->GetDesc1(&desc)) && !(desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE)) {
                            if (desc.VendorId == 0x10DE) hasNvidia = true;
                            else if (desc.VendorId == 0x1002) hasAmd = true;
                            else if (desc.VendorId == 0x8086) hasIntel = true;
                        }
                        adp->Release();
                    }
                }
                factory->Release();
            }
        }
        FreeLibrary(dxgiMod);
    }

    // Priority 1: NVIDIA Control Panel (preferred over Intel iGPU when both present)
    bool hasNvExt = false;
    {
        HKEY nvKey = nullptr;
        if (RegOpenKeyExW(HKEY_CLASSES_ROOT, L"Directory\\Background\\shellex\\ContextMenuHandlers\\NvCplDesktopContext", 0, KEY_READ, &nvKey) == ERROR_SUCCESS) {
            hasNvExt = true;
            RegCloseKey(nvKey);
        }
    }
    if (hasNvidia || hasNvExt) {
        const QString nvPkg = findInstalledAppxFamily(QStringLiteral("NVIDIACorp.NVIDIAControlPanel_"));
        if (!nvPkg.isEmpty()) {
            m_gpuVendor = QStringLiteral("nvidia");
            m_gpuLabel = QStringLiteral("NVIDIA Control Panel");
            m_gpuLaunchApp = QStringLiteral("explorer.exe");
            m_gpuLaunchArgs = QStringLiteral("shell:AppsFolder\\") + nvPkg + QStringLiteral("!NVIDIACorp.NVIDIAControlPanel");
            return;
        }
        const QString classicNv = QStringLiteral("C:/Program Files/NVIDIA Corporation/Control Panel Client/nvcplui.exe");
        if (QFileInfo::exists(classicNv)) {
            m_gpuVendor = QStringLiteral("nvidia");
            m_gpuLabel = QStringLiteral("NVIDIA Control Panel");
            m_gpuLaunchApp = QDir::toNativeSeparators(classicNv);
            return;
        }
        const QString drvDir = readClsidInProcDir(L"CLSID\\{3D1975AF-48C6-4f8e-A182-BE0E08FA86A9}\\InProcServer32");
        if (!drvDir.isEmpty() && QFileInfo::exists(drvDir + QStringLiteral("/nvcplui.exe"))) {
            m_gpuVendor = QStringLiteral("nvidia");
            m_gpuLabel = QStringLiteral("NVIDIA Control Panel");
            m_gpuLaunchApp = QDir::toNativeSeparators(drvDir + QStringLiteral("/nvcplui.exe"));
            return;
        }
    }

    // Priority 2: AMD Software (Adrenalin)
    if (hasAmd) {
        const QString amdClassic = QStringLiteral("C:/Program Files/AMD/CNext/CNext/RadeonSoftware.exe");
        if (QFileInfo::exists(amdClassic)) {
            m_gpuVendor = QStringLiteral("amd");
            m_gpuLabel = QStringLiteral("AMD Software");
            m_gpuLaunchApp = QDir::toNativeSeparators(amdClassic);
            return;
        }
        const QString amdPkg = findInstalledAppxFamily(QStringLiteral("AdvancedMicroDevicesInc-2.AMDRadeonSoftware_"));
        if (!amdPkg.isEmpty()) {
            m_gpuVendor = QStringLiteral("amd");
            m_gpuLabel = QStringLiteral("AMD Software");
            m_gpuLaunchApp = QStringLiteral("explorer.exe");
            m_gpuLaunchArgs = QStringLiteral("shell:AppsFolder\\") + amdPkg + QStringLiteral("!App");
            return;
        }
    }

    // Priority 3: Intel Graphics (fallback when no discrete NVIDIA/AMD driver panel is present)
    if (hasIntel) {
        const QString igccPkg = findInstalledAppxFamily(QStringLiteral("AppUp.IntelGraphicsExperience_"));
        if (!igccPkg.isEmpty()) {
            m_gpuVendor = QStringLiteral("intel");
            m_gpuLabel = QStringLiteral("Intel Graphics");
            m_gpuLaunchApp = QStringLiteral("explorer.exe");
            m_gpuLaunchArgs = QStringLiteral("shell:AppsFolder\\") + igccPkg + QStringLiteral("!App");
            return;
        }
        const QString arcPkg = findInstalledAppxFamily(QStringLiteral("AppUp.IntelArcControl_"));
        if (!arcPkg.isEmpty()) {
            m_gpuVendor = QStringLiteral("intel");
            m_gpuLabel = QStringLiteral("Intel Arc Control");
            m_gpuLaunchApp = QStringLiteral("explorer.exe");
            m_gpuLaunchArgs = QStringLiteral("shell:AppsFolder\\") + arcPkg + QStringLiteral("!App");
            return;
        }
        const QString gfxUi = QStringLiteral("C:/Windows/System32/GfxUIEx.exe");
        if (QFileInfo::exists(gfxUi)) {
            m_gpuVendor = QStringLiteral("intel");
            m_gpuLabel = QStringLiteral("Intel Graphics");
            m_gpuLaunchApp = QDir::toNativeSeparators(gfxUi);
            return;
        }
    }
#endif
}

QString SystemControlService::gpuControlPanelLabel()
{
    ensureGpuControlPanelDetected();
    return m_gpuLabel;
}

QString SystemControlService::gpuControlPanelVendor()
{
    ensureGpuControlPanelDetected();
    return m_gpuVendor;
}

bool SystemControlService::openGpuControlPanel()
{
#ifdef Q_OS_WIN
    ensureGpuControlPanelDetected();
    if (m_gpuLaunchApp.isEmpty())
        return false;
    const std::wstring wApp = m_gpuLaunchApp.toStdWString();
    const std::wstring wArgs = m_gpuLaunchArgs.toStdWString();
    const HINSTANCE rc = ShellExecuteW(nullptr, L"open", wApp.c_str(),
                                       wArgs.empty() ? nullptr : wArgs.c_str(),
                                       nullptr, SW_SHOWNORMAL);
    return reinterpret_cast<qintptr>(rc) > 32;
#else
    return false;
#endif
}

int SystemControlService::captureGlassRegion(int logicalX, int logicalY, int logicalW, int logicalH,
                                             int cornerRadius, bool darkMode)
{
#ifdef Q_OS_WIN
    if (logicalW < 8 || logicalH < 8)
        return 0;

    QScreen* pri = QGuiApplication::primaryScreen();
    const qreal dpr = (pri && pri->devicePixelRatio() > 0.0) ? pri->devicePixelRatio() : 1.0;
    const QRect priGeo = pri ? pri->geometry() : QRect(0, 0, 1920, 1080);

    const int px = qRound((priGeo.left() + logicalX) * dpr);
    const int py = qRound((priGeo.top() + logicalY) * dpr);
    const int pw = qBound(8, qRound(logicalW * dpr), 2048);
    const int ph = qBound(8, qRound(logicalH * dpr), 2048);

    HDC screenDc = GetDC(nullptr);
    if (!screenDc)
        return 0;
    HDC memDc = CreateCompatibleDC(screenDc);
    if (!memDc) {
        ReleaseDC(nullptr, screenDc);
        return 0;
    }

    BITMAPINFO bmi{};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = pw;
    bmi.bmiHeader.biHeight = -ph;
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;

    void* bits = nullptr;
    HBITMAP dib = CreateDIBSection(memDc, &bmi, DIB_RGB_COLORS, &bits, nullptr, 0);
    QImage rawCopy;
    if (dib && bits) {
        HGDIOBJ oldBmp = SelectObject(memDc, dib);
        if (BitBlt(memDc, 0, 0, pw, ph, screenDc, px, py, SRCCOPY)) {
            rawCopy = QImage(static_cast<const uchar*>(bits), pw, ph, pw * 4, QImage::Format_RGB32).copy();
        }
        SelectObject(memDc, oldBmp);
        DeleteObject(dib);
    } else if (dib) {
        DeleteObject(dib);
    }
    DeleteDC(memDc);
    ReleaseDC(nullptr, screenDc);

    if (rawCopy.isNull())
        return 0;

    const QImage blurred = DeskGlassProvider::smoothBlur(rawCopy, 2);
    QImage out(pw, ph, QImage::Format_ARGB32_Premultiplied);
    out.fill(Qt::transparent);

    QPainter painter(&out);
    painter.setRenderHint(QPainter::Antialiasing, true);
    painter.setRenderHint(QPainter::SmoothPixmapTransform, true);
    const qreal radPx = qMax<qreal>(0.0, cornerRadius * dpr);
    if (radPx > 0.5) {
        QPainterPath clipPath;
        clipPath.addRoundedRect(QRectF(0.0, 0.0, pw, ph), radPx, radPx);
        painter.setClipPath(clipPath);
    }
    painter.drawImage(QRect(0, 0, pw, ph), blurred);

    painter.fillRect(QRect(0, 0, pw, ph),
                     darkMode ? QColor(14, 18, 28, 152) : QColor(244, 248, 255, 118));
    QLinearGradient sheen(0, 0, 0, ph);
    sheen.setColorAt(0.0, QColor(255, 255, 255, darkMode ? 34 : 72));
    sheen.setColorAt(0.35, QColor(255, 255, 255, 4));
    sheen.setColorAt(1.0, QColor(0, 0, 0, darkMode ? 32 : 12));
    painter.fillRect(QRect(0, 0, pw, ph), sheen);
    painter.end();

    return DeskGlassProvider::storeRegionCapture(out);
#else
    Q_UNUSED(logicalX)
    Q_UNUSED(logicalY)
    Q_UNUSED(logicalW)
    Q_UNUSED(logicalH)
    Q_UNUSED(cornerRadius)
    Q_UNUSED(darkMode)
    return 0;
#endif
}

void SystemControlService::setBeforeQuitCallback(std::function<void()> cb)
{
    m_beforeQuitCallback = std::move(cb);
}

void SystemControlService::quitApp()
{
    if (m_beforeQuitCallback)
        m_beforeQuitCallback();
    QCoreApplication::quit();
}

void SystemControlService::triggerQuickPanelToggle()
{
    if (m_quickPanelToggleTimer.isValid() && m_quickPanelToggleTimer.elapsed() < 150)
        return;
    m_quickPanelToggleTimer.start();
    emit quickPanelToggleRequested();
}

bool SystemControlService::nativeEventFilter(const QByteArray& eventType, void* message, qintptr* result)
{
    Q_UNUSED(result);
#ifdef Q_OS_WIN
    if (eventType == "windows_generic_MSG" || eventType == "windows_dispatcher_MSG") {
        const MSG* msg = static_cast<const MSG*>(message);
        if (msg && msg->hwnd == static_cast<HWND>(m_hotkeyMsgHwnd)) {
            if (msg->message == kLlAltSpaceMsg) {
                emit spotlightToggleRequested();
                return true;
            }
            if (msg->message == kLlQuickPanelMsg) {
                triggerQuickPanelToggle();
                return true;
            }
            if (msg->message == kLlVolUpMsg) {
                emit volumeStepRequested(2);
                return true;
            }
            if (msg->message == kLlVolDownMsg) {
                emit volumeStepRequested(-2);
                return true;
            }
            if (msg->message == kLlVolMuteMsg) {
                emit volumeMuteToggleRequested();
                return true;
            }
            if (msg->message == kLlAltTabStepMsg) {
                const int delta = (static_cast<qintptr>(msg->wParam) < 0) ? -1 : 1;
                if (!m_altTabUiRevealed) {
                    if (!m_altTabUiPending) {
                        m_altTabUiPending = true;
                        m_altTabPendingDelta = delta;
                        m_altTabRevealTimer.start();
                    } else {
                        m_altTabRevealTimer.stop();
                        m_altTabUiPending = false;
                        m_altTabUiRevealed = true;
                        emit altTabStepRequested(m_altTabPendingDelta);
                        emit altTabStepRequested(delta);
                    }
                } else {
                    emit altTabStepRequested(delta);
                }
                return true;
            }
            if (msg->message == kLlAltTabCommitMsg) {
                if (m_altTabUiPending && !m_altTabUiRevealed) {
                    m_altTabRevealTimer.stop();
                    m_altTabUiPending = false;
                    emit altTabQuickSwitchRequested(m_altTabPendingDelta);
                } else {
                    m_altTabRevealTimer.stop();
                    m_altTabUiPending = false;
                    m_altTabUiRevealed = false;
                    emit altTabCommitRequested();
                }
                return true;
            }
            if (msg->message == kLlAltTabCancelMsg) {
                m_altTabRevealTimer.stop();
                m_altTabUiPending = false;
                m_altTabUiRevealed = false;
                emit altTabCancelRequested();
                return true;
            }
            if (msg->message == kLlAltTabCloseMsg) {
                if (m_altTabUiPending && !m_altTabUiRevealed) {
                    m_altTabRevealTimer.stop();
                    m_altTabUiPending = false;
                    m_altTabUiRevealed = true;
                    emit altTabStepRequested(m_altTabPendingDelta);
                }
                if (m_altTabUiRevealed)
                    emit altTabCloseSelectedRequested();
                return true;
            }
            if (msg->message == kLlDesktopRmbMsg) {
                const qint32 physX = static_cast<qint32>(static_cast<qintptr>(msg->wParam));
                const qint32 physY = static_cast<qint32>(msg->lParam);
                m_lastDesktopPhysX = physX;
                m_lastDesktopPhysY = physY;
                m_hasLastDesktopPhys = true;
                const HMONITOR priMon = MonitorFromPoint(POINT{ 0, 0 }, MONITOR_DEFAULTTOPRIMARY);
                MONITORINFO mi{};
                mi.cbSize = sizeof(mi);
                int logicalX = physX;
                int logicalY = physY;
                if (GetMonitorInfoW(priMon, &mi)) {
                    QScreen* pri = QGuiApplication::primaryScreen();
                    const qreal dpr = (pri && pri->devicePixelRatio() > 0.0) ? pri->devicePixelRatio() : 1.0;
                    logicalX = qRound(static_cast<double>(physX - mi.rcMonitor.left) / dpr);
                    logicalY = qRound(static_cast<double>(physY - mi.rcMonitor.top) / dpr);
                }
                emit desktopContextMenuRequested(logicalX, logicalY);
                return true;
            }
        }
        if (msg && msg->message == WM_HOTKEY) {
            const int id = static_cast<int>(msg->wParam);
            if (id == kQuickPanelHotkeyId) {
                triggerQuickPanelToggle();
                return true;
            }
            if (id == kSpotlightHotkeyId) {
                emit spotlightToggleRequested();
                return true;
            }
            if (id == kClipboardHotkeyId) {
                emit clipboardToggleRequested();
                return true;
            }
            if (id == kTaskbarToggleHotkeyId) {
                emit taskbarToggleRequested();
                return true;
            }
            if (id == kGameModeHotkeyId) {
                emit gameModeToggleRequested();
                return true;
            }
            if (id == kTerminalHotkeyId) {
                emit terminalLaunchRequested();
                return true;
            }
        }
    }
#else
    Q_UNUSED(eventType);
    Q_UNUSED(message);
#endif
    return false;
}

void SystemControlService::refresh()
{
    readBrightness();
    readDarkMode();
    readNetwork();
    readLaunchAtStartup();
    emit stateChanged();
}

void SystemControlService::readNetwork()
{
    QString bestIp;
    QString bestType = QStringLiteral("Offline");
    const auto ifaces = QNetworkInterface::allInterfaces();
    for (const QNetworkInterface& iface : ifaces) {
        const auto flags = iface.flags();
        if (!flags.testFlag(QNetworkInterface::IsUp)
            || !flags.testFlag(QNetworkInterface::IsRunning)
            || flags.testFlag(QNetworkInterface::IsLoopBack)) {
            continue;
        }
        const QString lname = iface.humanReadableName().toLower();
        if (lname.contains(QStringLiteral("vmware"))
            || lname.contains(QStringLiteral("virtualbox"))
            || lname.contains(QStringLiteral("vethernet"))
            || lname.contains(QStringLiteral("hyper-v"))
            || lname.contains(QStringLiteral("tailscale"))
            || lname.contains(QStringLiteral("radmin"))
            || lname.contains(QStringLiteral("zerotier"))
            || lname.contains(QStringLiteral("hamachi"))
            || lname.contains(QStringLiteral("wireguard"))
            || lname.contains(QStringLiteral("openvpn"))
            || lname.contains(QStringLiteral("wintun"))
            || lname.contains(QStringLiteral("loopback"))) {
            continue;
        }
        for (const QNetworkAddressEntry& entry : iface.addressEntries()) {
            const QHostAddress ip = entry.ip();
            if (ip.protocol() != QAbstractSocket::IPv4Protocol)
                continue;
            const QString ipStr = ip.toString();
            if (ipStr.startsWith(QStringLiteral("169.254.")))
                continue;
            bestIp = ipStr;
            bestType = (iface.type() == QNetworkInterface::Wifi)
                ? QStringLiteral("Wi-Fi")
                : QStringLiteral("Ethernet");
            break;
        }
        if (!bestIp.isEmpty() && bestType == QStringLiteral("Ethernet"))
            break;
    }
    m_localIp = bestIp;
    m_networkType = bestType;
}

void SystemControlService::readDarkMode()
{
#ifdef Q_OS_WIN
    QSettings reg(QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"),
                  QSettings::NativeFormat);
    m_darkMode = (reg.value(QStringLiteral("AppsUseLightTheme"), 0).toInt() == 0);
#endif
}

void SystemControlService::toggleDarkMode()
{
#ifdef Q_OS_WIN
    const int nextVal = m_darkMode ? 1 : 0;
    QSettings reg(QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"),
                  QSettings::NativeFormat);
    reg.setValue(QStringLiteral("AppsUseLightTheme"), nextVal);
    reg.setValue(QStringLiteral("SystemUsesLightTheme"), nextVal);
    reg.sync();
    SendMessageTimeoutW(HWND_BROADCAST, WM_SETTINGCHANGE, 0,
                        reinterpret_cast<LPARAM>(L"ImmersiveColorSet"),
                        SMTO_ABORTIFHUNG, 500, nullptr);
    m_darkMode = (nextVal == 0);
    emit stateChanged();
    emit darkModeOsdRequested(m_darkMode);
#endif
}

#ifdef Q_OS_WIN
namespace {
QHash<QString, QString> friendlyNamesByGdiDevice()
{
    QHash<QString, QString> map;
    UINT32 numPaths = 0, numModes = 0;
    if (GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &numPaths, &numModes) != ERROR_SUCCESS
        || numPaths == 0) {
        return map;
    }
    QVector<DISPLAYCONFIG_PATH_INFO> paths(numPaths);
    QVector<DISPLAYCONFIG_MODE_INFO> modes(numModes);
    if (QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, &numPaths, paths.data(), &numModes, modes.data(), nullptr) != ERROR_SUCCESS)
        return map;

    for (UINT32 i = 0; i < numPaths; ++i) {
        DISPLAYCONFIG_SOURCE_DEVICE_NAME srcName{};
        srcName.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME;
        srcName.header.size = sizeof(srcName);
        srcName.header.adapterId = paths[i].sourceInfo.adapterId;
        srcName.header.id = paths[i].sourceInfo.id;
        if (DisplayConfigGetDeviceInfo(&srcName.header) != ERROR_SUCCESS)
            continue;

        DISPLAYCONFIG_TARGET_DEVICE_NAME tgtName{};
        tgtName.header.type = DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME;
        tgtName.header.size = sizeof(tgtName);
        tgtName.header.adapterId = paths[i].targetInfo.adapterId;
        tgtName.header.id = paths[i].targetInfo.id;
        if (DisplayConfigGetDeviceInfo(&tgtName.header) != ERROR_SUCCESS)
            continue;

        const QString gdi = QString::fromWCharArray(srcName.viewGdiDeviceName).trimmed();
        const QString friendly = QString::fromWCharArray(tgtName.monitorFriendlyDeviceName).trimmed();
        if (!gdi.isEmpty() && !friendly.isEmpty())
            map.insert(gdi.toUpper(), friendly);
    }
    return map;
}

BOOL CALLBACK collectMonitorsProc(HMONITOR hMon, HDC, LPRECT, LPARAM lParam)
{
    auto* list = reinterpret_cast<QVector<HMONITOR>*>(lParam);
    list->append(hMon);
    return TRUE;
}
} // namespace
#endif

void SystemControlService::readBrightness()
{
#ifdef Q_OS_WIN
    const bool wasInitialized = m_brightnessInitialized;
    const bool prevSupported = m_brightnessSupported;
    const int prevBrightness = m_brightness;

    m_brightnessSupported = false;
    m_monitorName.clear();
    m_monitors.clear();

    const auto& api = Dxva2Api::instance();
    if (!api.valid())
        return;

    QVector<HMONITOR> hmons;
    EnumDisplayMonitors(nullptr, nullptr, collectMonitorsProc, reinterpret_cast<LPARAM>(&hmons));
    const QHash<QString, QString> friendlyMap = friendlyNamesByGdiDevice();

    int idx = 0;
    for (HMONITOR hMon : hmons) {
        MONITORINFOEXW mi{};
        mi.cbSize = sizeof(mi);
        QString gdiName;
        if (GetMonitorInfoW(hMon, &mi))
            gdiName = QString::fromWCharArray(mi.szDevice).trimmed().toUpper();

        DWORD count = 0;
        if (!api.getNum(hMon, &count) || count == 0)
            continue;

        QVector<PhysicalMonitor> mons(static_cast<int>(count));
        if (!api.getPhys(hMon, count, mons.data()))
            continue;

        for (DWORD i = 0; i < count; ++i) {
            DWORD minB = 0, curB = 0, maxB = 100;
            if (api.getBright(mons[i].hPhysicalMonitor, &minB, &curB, &maxB) && maxB > minB) {
                const int pct = qBound(0, qRound((static_cast<double>(curB - minB) / (maxB - minB)) * 100.0), 100);
                QString name = friendlyMap.value(gdiName);
                if (name.isEmpty())
                    name = QString::fromWCharArray(mons[i].szPhysicalMonitorDescription).trimmed();
                if (name.isEmpty())
                    name = QStringLiteral("Màn hình %1").arg(idx + 1);

                QVariantMap m;
                m.insert(QStringLiteral("index"), idx);
                m.insert(QStringLiteral("name"), name);
                m.insert(QStringLiteral("brightness"), pct);
                m_monitors.append(m);

                if (!m_brightnessSupported) {
                    m_brightnessSupported = true;
                    m_brightness = pct;
                    m_monitorName = name;
                }
                ++idx;
            }
        }
        api.destroyPhys(count, mons.data());
    }

    m_brightnessInitialized = true;
    if (wasInitialized && prevSupported && m_brightnessSupported && m_brightness != prevBrightness) {
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        if ((!m_startupTimer.isValid() || m_startupTimer.elapsed() >= 800)
            && now - m_lastSelfBrightnessMs > 500) {
            emit brightnessOsdRequested(m_brightness);
        }
    }
#endif
}

void SystemControlService::setBrightness(int percent)
{
    setMonitorBrightness(0, percent);
}

void SystemControlService::setMonitorBrightness(int index, int percent)
{
#ifdef Q_OS_WIN
    const int clamped = qBound(0, percent, 100);
    const auto& api = Dxva2Api::instance();
    if (!api.valid())
        return;

    QVector<HMONITOR> hmons;
    EnumDisplayMonitors(nullptr, nullptr, collectMonitorsProc, reinterpret_cast<LPARAM>(&hmons));

    int curIdx = 0;
    for (HMONITOR hMon : hmons) {
        DWORD count = 0;
        if (!api.getNum(hMon, &count) || count == 0)
            continue;
        QVector<PhysicalMonitor> mons(static_cast<int>(count));
        if (!api.getPhys(hMon, count, mons.data()))
            continue;
        for (DWORD i = 0; i < count; ++i) {
            DWORD minB = 0, curB = 0, maxB = 100;
            if (api.getBright(mons[i].hPhysicalMonitor, &minB, &curB, &maxB) && maxB > minB) {
                if (curIdx == index) {
                    const DWORD target = minB + static_cast<DWORD>(qRound((clamped / 100.0) * (maxB - minB)));
                    api.setBright(mons[i].hPhysicalMonitor, target);
                    if (index < m_monitors.size()) {
                        QVariantMap m = m_monitors[index].toMap();
                        m.insert(QStringLiteral("brightness"), clamped);
                        m_monitors[index] = m;
                    }
                    if (index == 0)
                        m_brightness = clamped;
                }
                ++curIdx;
            }
        }
        api.destroyPhys(count, mons.data());
    }
    m_lastSelfBrightnessMs = QDateTime::currentMSecsSinceEpoch();
    emit stateChanged();
    if (index == 0)
        emit brightnessOsdRequested(clamped);
#else
    Q_UNUSED(index);
    Q_UNUSED(percent);
#endif
}

void SystemControlService::setDisplayMode(const QString& mode)
{
#ifdef Q_OS_WIN
    QString arg;
    if (mode == QStringLiteral("internal")) arg = QStringLiteral("/internal");
    else if (mode == QStringLiteral("clone")) arg = QStringLiteral("/clone");
    else if (mode == QStringLiteral("extend")) arg = QStringLiteral("/extend");
    else if (mode == QStringLiteral("external")) arg = QStringLiteral("/external");
    if (!arg.isEmpty())
        QProcess::startDetached(QStringLiteral("DisplaySwitch.exe"), { arg });
#else
    Q_UNUSED(mode);
#endif
}

void SystemControlService::openSettings(const QString& uri)
{
#ifdef Q_OS_WIN
    const std::wstring wUri = uri.toStdWString();
    ShellExecuteW(nullptr, L"open", wUri.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
#else
    Q_UNUSED(uri);
#endif
}

void SystemControlService::lockScreen()
{
#ifdef Q_OS_WIN
    LockWorkStation();
#endif
}

void SystemControlService::sleepPc()
{
#ifdef Q_OS_WIN
    using FnSetSuspendState = BOOLEAN(WINAPI*)(BOOLEAN, BOOLEAN, BOOLEAN);
    HMODULE powr = LoadLibraryW(L"powrprof.dll");
    auto pSuspend = powr ? reinterpret_cast<FnSetSuspendState>(GetProcAddress(powr, "SetSuspendState")) : nullptr;
    if (!pSuspend || !pSuspend(FALSE, FALSE, FALSE)) {
        QProcess::startDetached(QStringLiteral("rundll32.exe"),
                                { QStringLiteral("powrprof.dll,SetSuspendState"), QStringLiteral("0,1,0") });
    }
#endif
}

void SystemControlService::shutdownPc()
{
#ifdef Q_OS_WIN
    enableShutdownPrivilege();
    if (!ExitWindowsEx(EWX_POWEROFF | EWX_FORCEIFHUNG,
                       SHTDN_REASON_MAJOR_OTHER | SHTDN_REASON_MINOR_OTHER | SHTDN_REASON_FLAG_PLANNED)) {
        QProcess::startDetached(QStringLiteral("shutdown.exe"),
                                { QStringLiteral("/s"), QStringLiteral("/t"), QStringLiteral("0") });
    }
#endif
}

void SystemControlService::restartPc()
{
#ifdef Q_OS_WIN
    enableShutdownPrivilege();
    if (!ExitWindowsEx(EWX_REBOOT | EWX_FORCEIFHUNG,
                       SHTDN_REASON_MAJOR_OTHER | SHTDN_REASON_MINOR_OTHER | SHTDN_REASON_FLAG_PLANNED)) {
        QProcess::startDetached(QStringLiteral("shutdown.exe"),
                                { QStringLiteral("/r"), QStringLiteral("/t"), QStringLiteral("0") });
    }
#endif
}

void SystemControlService::hibernatePc()
{
#ifdef Q_OS_WIN
    enableShutdownPrivilege();
    using FnSetSuspendState = BOOLEAN(WINAPI*)(BOOLEAN, BOOLEAN, BOOLEAN);
    HMODULE powr = LoadLibraryW(L"powrprof.dll");
    auto pSuspend = powr ? reinterpret_cast<FnSetSuspendState>(GetProcAddress(powr, "SetSuspendState")) : nullptr;
    if (!pSuspend || !pSuspend(TRUE, FALSE, FALSE)) {
        QProcess::startDetached(QStringLiteral("shutdown.exe"), { QStringLiteral("/h") });
    }
#endif
}

void SystemControlService::signOut()
{
#ifdef Q_OS_WIN
    if (!ExitWindowsEx(EWX_LOGOFF | EWX_FORCEIFHUNG, 0)) {
        QProcess::startDetached(QStringLiteral("shutdown.exe"), { QStringLiteral("/l") });
    }
#endif
}

#ifdef Q_OS_WIN
static QString openFileDialogWin(const QString& title, const QString& defaultTitle,
                                 const wchar_t* filter, bool returnFileUrl)
{
    using FnGetOpenFileNameW = BOOL(WINAPI*)(LPOPENFILENAMEW);
    HMODULE comdlg = LoadLibraryW(L"comdlg32.dll");
    auto pGetOpen = comdlg ? reinterpret_cast<FnGetOpenFileNameW>(GetProcAddress(comdlg, "GetOpenFileNameW")) : nullptr;
    if (!pGetOpen)
        return {};

    HWND ownerHwnd = nullptr;
    if (QWindow* fw = QGuiApplication::focusWindow()) {
        HWND h = reinterpret_cast<HWND>(fw->winId());
        if (h && IsWindow(h))
            ownerHwnd = h;
    }
    if (!ownerHwnd) {
        const auto wins = QGuiApplication::topLevelWindows();
        for (QWindow* w : wins) {
            if (!w || !w->isVisible())
                continue;
            HWND h = reinterpret_cast<HWND>(w->winId());
            if (h && IsWindow(h) && (GetWindowLongPtrW(h, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0) {
                ownerHwnd = h;
                break;
            }
        }
        if (!ownerHwnd) {
            for (QWindow* w : wins) {
                if (!w || !w->isVisible())
                    continue;
                HWND h = reinterpret_cast<HWND>(w->winId());
                if (h && IsWindow(h)) {
                    ownerHwnd = h;
                    break;
                }
            }
        }
    }
    HWND tempOwner = nullptr;
    if (!ownerHwnd) {
        tempOwner = CreateWindowExW(0, L"STATIC", L"SekaiDesk", WS_POPUP,
                                    0, 0, 0, 0, nullptr, nullptr,
                                    GetModuleHandleW(nullptr), nullptr);
        ownerHwnd = tempOwner;
    }

    wchar_t fileBuf[MAX_PATH * 4]{};
    const std::wstring wTitle = title.isEmpty() ? defaultTitle.toStdWString() : title.toStdWString();
    OPENFILENAMEW ofn{};
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner = ownerHwnd;
    ofn.lpstrFilter = filter;
    ofn.lpstrFile = fileBuf;
    ofn.nMaxFile = static_cast<DWORD>(sizeof(fileBuf) / sizeof(wchar_t));
    ofn.lpstrTitle = wTitle.c_str();
    ofn.Flags = OFN_EXPLORER | OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
    const BOOL ok = pGetOpen(&ofn);
    if (tempOwner)
        DestroyWindow(tempOwner);
    if (ok) {
        const QString path = QString::fromWCharArray(fileBuf);
        return returnFileUrl ? QUrl::fromLocalFile(path).toString() : path;
    }
    return {};
}
#endif

QString SystemControlService::pickImageFile(const QString& title)
{
#ifdef Q_OS_WIN
    return openFileDialogWin(
        title, QStringLiteral("Chọn hình ảnh"),
        L"Tệp hình ảnh (*.png;*.jpg;*.jpeg;*.webp)\0*.png;*.jpg;*.jpeg;*.webp\0Tất cả tệp (*.*)\0*.*\0\0",
        true);
#else
    Q_UNUSED(title);
    return {};
#endif
}

QString SystemControlService::pickExecutableFile(const QString& title)
{
#ifdef Q_OS_WIN
    return openFileDialogWin(
        title, QStringLiteral("Chọn tệp thực thi game"),
        L"Tệp thực thi (*.exe)\0*.exe\0Tất cả tệp (*.*)\0*.*\0\0",
        false);
#else
    Q_UNUSED(title);
    return {};
#endif
}

#ifdef Q_OS_WIN
namespace {
struct WlanIfaceInfo {
    GUID InterfaceGuid;
    WCHAR strInterfaceDescription[256];
    int isState;
};
struct WlanIfaceInfoList {
    DWORD dwNumberOfItems;
    DWORD dwIndex;
    WlanIfaceInfo InterfaceInfo[1];
};
struct WlanSsid {
    ULONG uSSIDLength;
    UCHAR ucSSID[32];
};
struct WlanAvailNet {
    WCHAR strProfileName[256];
    WlanSsid dot11Ssid;
    int dot11BssType;
    ULONG uNumberOfBssids;
    BOOL bNetworkConnectable;
    DWORD wlanNotConnectableReason;
    ULONG uNumberOfPhyTypes;
    int dot11PhyTypes[8];
    BOOL bMorePhyTypes;
    ULONG wlanSignalQuality;
    BOOL bSecurityEnabled;
    int dot11DefaultAuthAlgorithm;
    int dot11DefaultCipherAlgorithm;
    DWORD dwFlags;
    DWORD dwReserved;
};
struct WlanAvailNetList {
    DWORD dwNumberOfItems;
    DWORD dwIndex;
    WlanAvailNet Network[1];
};
struct WlanPhyRadioState {
    DWORD dwPhyIndex;
    int dot11SoftwareRadioState;
    int dot11HardwareRadioState;
};
struct WlanRadioState {
    DWORD dwNumberOfPhys;
    WlanPhyRadioState PhyRadioState[64];
};
struct WlanConnParams {
    int wlanConnectionMode;
    LPCWSTR strProfile;
    WlanSsid* pDot11Ssid;
    void* pDesiredBssidList;
    int dot11BssType;
    DWORD dwFlags;
};

struct BthRadioParams { DWORD dwSize; };
struct BthDeviceSearchParams {
    DWORD dwSize;
    BOOL fReturnAuthenticated;
    BOOL fReturnRemembered;
    BOOL fReturnUnknown;
    BOOL fReturnConnected;
    BOOL fIssueInquiry;
    UCHAR cTimeoutMultiplier;
    HANDLE hRadio;
};
struct BthDeviceInfo {
    DWORD dwSize;
    ULONGLONG Address;
    ULONG ulClassofDevice;
    BOOL fConnected;
    BOOL fRemembered;
    BOOL fAuthenticated;
    SYSTEMTIME stLastSeen;
    SYSTEMTIME stLastUsed;
    WCHAR szName[248];
};

// Lightweight WinRT Windows.Devices.Radios.Radio COM helper (no C++/WinRT headers needed)
namespace WinRtRadio {
inline void** vtbl(void* obj) { return *reinterpret_cast<void***>(obj); }
inline HRESULT qi(void* obj, const GUID& iid, void** out) {
    return reinterpret_cast<HRESULT(WINAPI*)(void*, const GUID*, void**)>(vtbl(obj)[0])(obj, &iid, out);
}
inline ULONG release(void* obj) {
    return obj ? reinterpret_cast<ULONG(WINAPI*)(void*)>(vtbl(obj)[2])(obj) : 0;
}

bool waitAsync(void* asyncOp, int timeoutMs = 2500) {
    static const GUID kIIDAsyncInfo = {0x00000036, 0x0000, 0x0000, {0xC0,0x00,0x00,0x00,0x00,0x00,0x00,0x46}};
    void* info = nullptr;
    if (FAILED(qi(asyncOp, kIIDAsyncInfo, &info)) || !info)
        return false;
    auto pStatus = reinterpret_cast<HRESULT(WINAPI*)(void*, int*)>(vtbl(info)[7]);
    int status = 0;
    const DWORD start = GetTickCount();
    while (SUCCEEDED(pStatus(info, &status)) && status == 0) {
        if (static_cast<int>(GetTickCount() - start) >= timeoutMs)
            break;
        Sleep(10);
    }
    release(info);
    return status == 1; // AsyncStatus::Completed
}

template <typename Fn>
bool withRadios(Fn&& fn) {
    bool ok = false;
    std::thread worker([&]() {
        HMODULE combase = LoadLibraryW(L"combase.dll");
        if (!combase) return;
        using FnRoInit = HRESULT(WINAPI*)(int);
        using FnRoUninit = void(WINAPI*)();
        using FnRoFactory = HRESULT(WINAPI*)(void*, const GUID&, void**);
        using FnWinStrRef = HRESULT(WINAPI*)(PCWSTR, UINT32, void*, void**);

        auto pRoInit = reinterpret_cast<FnRoInit>(GetProcAddress(combase, "RoInitialize"));
        auto pRoUninit = reinterpret_cast<FnRoUninit>(GetProcAddress(combase, "RoUninitialize"));
        auto pRoFactory = reinterpret_cast<FnRoFactory>(GetProcAddress(combase, "RoGetActivationFactory"));
        auto pWinStrRef = reinterpret_cast<FnWinStrRef>(GetProcAddress(combase, "WindowsCreateStringReference"));
        if (!pRoInit || !pRoFactory || !pWinStrRef) return;

        const HRESULT hrInit = pRoInit(1 /*RO_INIT_MULTITHREADED*/);
        const bool didInit = SUCCEEDED(hrInit);

        static const GUID kIIDRadioStatics = {0x5FB6A12E, 0x67CB, 0x46AE, {0xAA,0xE9,0x65,0x91,0x9F,0x86,0xEF,0xF4}};
        alignas(8) unsigned char strHdr[32]{};
        void* hClass = nullptr;
        const wchar_t* cls = L"Windows.Devices.Radios.Radio";
        if (SUCCEEDED(pWinStrRef(cls, 28, strHdr, &hClass)) && hClass) {
            void* statics = nullptr;
            if (SUCCEEDED(pRoFactory(hClass, kIIDRadioStatics, &statics)) && statics) {
                void* op = nullptr;
                auto pGetRadios = reinterpret_cast<HRESULT(WINAPI*)(void*, void**)>(vtbl(statics)[6]);
                if (SUCCEEDED(pGetRadios(statics, &op)) && op) {
                    if (waitAsync(op)) {
                        void* list = nullptr;
                        auto pGetResults = reinterpret_cast<HRESULT(WINAPI*)(void*, void**)>(vtbl(op)[8]);
                        if (SUCCEEDED(pGetResults(op, &list)) && list) {
                            UINT32 count = 0;
                            auto pSize = reinterpret_cast<HRESULT(WINAPI*)(void*, UINT32*)>(vtbl(list)[7]);
                            auto pGetAt = reinterpret_cast<HRESULT(WINAPI*)(void*, UINT32, void**)>(vtbl(list)[6]);
                            if (SUCCEEDED(pSize(list, &count))) {
                                ok = true;
                                for (UINT32 i = 0; i < count; ++i) {
                                    void* radio = nullptr;
                                    if (SUCCEEDED(pGetAt(list, i, &radio)) && radio) {
                                        int kind = 0, state = 0;
                                        auto pGetKind = reinterpret_cast<HRESULT(WINAPI*)(void*, int*)>(vtbl(radio)[11]);
                                        auto pGetState = reinterpret_cast<HRESULT(WINAPI*)(void*, int*)>(vtbl(radio)[9]);
                                        if (SUCCEEDED(pGetKind(radio, &kind)) && SUCCEEDED(pGetState(radio, &state))) {
                                            fn(radio, kind, state);
                                        }
                                        release(radio);
                                    }
                                }
                            }
                            release(list);
                        }
                    }
                    release(op);
                }
                release(statics);
            }
        }
        if (didInit && pRoUninit) pRoUninit();
    });
    worker.join();
    return ok;
}

bool queryRadio(int targetKind, bool& supported, bool& enabled) {
    supported = false;
    enabled = false;
    return withRadios([&](void* /*radio*/, int kind, int state) {
        if (kind == targetKind) {
            supported = true;
            if (state == 1 /*RadioState::On*/)
                enabled = true;
        }
    });
}

bool setRadioState(int targetKind, int nextState) {
    bool changed = false;
    withRadios([&](void* radio, int kind, int /*state*/) {
        if (kind == targetKind) {
            void* setOp = nullptr;
            auto pSetState = reinterpret_cast<HRESULT(WINAPI*)(void*, int, void**)>(vtbl(radio)[6]);
            if (SUCCEEDED(pSetState(radio, nextState, &setOp)) && setOp) {
                if (waitAsync(setOp, 3000)) {
                    int accessStatus = 0;
                    auto pRes = reinterpret_cast<HRESULT(WINAPI*)(void*, int*)>(vtbl(setOp)[8]);
                    if (SUCCEEDED(pRes(setOp, &accessStatus)) && accessStatus == 1 /*Allowed*/)
                        changed = true;
                }
                release(setOp);
            }
        }
    });
    return changed;
}
} // namespace WinRtRadio
} // namespace
#endif

void SystemControlService::refreshWifi()
{
#ifdef Q_OS_WIN
    if (m_wifiBusy.exchange(true))
        return;

    m_wifiScanning = true;
    emit wifiChanged();

    QPointer<SystemControlService> self(this);
    std::thread([self]() {
        bool supported = false;
        bool enabled = false;
        QVariantList netsOut;

        bool rtSupported = false;
        bool rtEnabled = false;
        if (WinRtRadio::queryRadio(1 /*WiFi*/, rtSupported, rtEnabled) && rtSupported) {
            supported = true;
            enabled = rtEnabled;
        }

        HMODULE mod = LoadLibraryW(L"wlanapi.dll");
        if (mod) {
            using FnOpen = DWORD(WINAPI*)(DWORD, PVOID, PDWORD, PHANDLE);
            using FnClose = DWORD(WINAPI*)(HANDLE, PVOID);
            using FnEnum = DWORD(WINAPI*)(HANDLE, PVOID, WlanIfaceInfoList**);
            using FnFree = void(WINAPI*)(PVOID);
            using FnQuery = DWORD(WINAPI*)(HANDLE, const GUID*, int, PVOID, PDWORD, PVOID*, PVOID);
            using FnScan = DWORD(WINAPI*)(HANDLE, const GUID*, const WlanSsid*, PVOID, PVOID);
            using FnAvail = DWORD(WINAPI*)(HANDLE, const GUID*, DWORD, PVOID, WlanAvailNetList**);

            auto pOpen = reinterpret_cast<FnOpen>(GetProcAddress(mod, "WlanOpenHandle"));
            auto pClose = reinterpret_cast<FnClose>(GetProcAddress(mod, "WlanCloseHandle"));
            auto pEnum = reinterpret_cast<FnEnum>(GetProcAddress(mod, "WlanEnumInterfaces"));
            auto pFree = reinterpret_cast<FnFree>(GetProcAddress(mod, "WlanFreeMemory"));
            auto pQuery = reinterpret_cast<FnQuery>(GetProcAddress(mod, "WlanQueryInterface"));
            auto pScan = reinterpret_cast<FnScan>(GetProcAddress(mod, "WlanScan"));
            auto pAvail = reinterpret_cast<FnAvail>(GetProcAddress(mod, "WlanGetAvailableNetworkList"));
            if (pOpen && pClose && pEnum && pFree && pAvail) {
                DWORD negVer = 0;
                HANDLE hClient = nullptr;
                if (pOpen(2, nullptr, &negVer, &hClient) == ERROR_SUCCESS && hClient) {
                    WlanIfaceInfoList* ifList = nullptr;
                    if (pEnum(hClient, nullptr, &ifList) == ERROR_SUCCESS && ifList && ifList->dwNumberOfItems > 0) {
                        supported = true;
                        const GUID guid = ifList->InterfaceInfo[0].InterfaceGuid;
                        if (!rtSupported && pQuery) {
                            DWORD sz = 0;
                            WlanRadioState* rs = nullptr;
                            if (pQuery(hClient, &guid, 7 /*wlan_intf_opcode_radio_state*/, nullptr, &sz,
                                       reinterpret_cast<PVOID*>(&rs), nullptr) == ERROR_SUCCESS && rs) {
                                if (rs->dwNumberOfPhys > 0)
                                    enabled = (rs->PhyRadioState[0].dot11SoftwareRadioState == 1);
                                pFree(rs);
                            }
                        }

                        if (enabled) {
                            if (pScan)
                                pScan(hClient, &guid, nullptr, nullptr, nullptr);
                            WlanAvailNetList* nets = nullptr;
                            if (pAvail(hClient, &guid, 0, nullptr, &nets) == ERROR_SUCCESS && nets) {
                                QHash<QString, int> seenIdx;
                                for (DWORD i = 0; i < nets->dwNumberOfItems; ++i) {
                                    const WlanAvailNet& n = nets->Network[i];
                                    if (n.dot11Ssid.uSSIDLength == 0)
                                        continue;
                                    const QString ssid = QString::fromUtf8(
                                        reinterpret_cast<const char*>(n.dot11Ssid.ucSSID),
                                        static_cast<int>(qMin<ULONG>(n.dot11Ssid.uSSIDLength, 32)));
                                    const bool connected = (n.dwFlags & 0x1) != 0;
                                    const QString profile = QString::fromWCharArray(n.strProfileName);
                                    const int sig = static_cast<int>(n.wlanSignalQuality);
                                    if (seenIdx.contains(ssid)) {
                                        const int idx = seenIdx.value(ssid);
                                        QVariantMap old = netsOut[idx].toMap();
                                        if (connected || sig > old.value(QStringLiteral("signal")).toInt()) {
                                            old.insert(QStringLiteral("signal"), sig);
                                            old.insert(QStringLiteral("connected"), connected || old.value(QStringLiteral("connected")).toBool());
                                            if (!profile.isEmpty())
                                                old.insert(QStringLiteral("profile"), profile);
                                            netsOut[idx] = old;
                                        }
                                        continue;
                                    }
                                    QVariantMap m;
                                    m.insert(QStringLiteral("ssid"), ssid);
                                    m.insert(QStringLiteral("profile"), profile);
                                    m.insert(QStringLiteral("signal"), sig);
                                    m.insert(QStringLiteral("secured"), n.bSecurityEnabled != FALSE);
                                    m.insert(QStringLiteral("connected"), connected);
                                    seenIdx.insert(ssid, netsOut.size());
                                    netsOut.append(m);
                                }
                                pFree(nets);
                            }
                        }
                        pFree(ifList);
                    }
                    pClose(hClient, nullptr);
                }
            }
        }

        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self, supported, enabled, netsOut]() {
            if (!self)
                return;
            self->m_wifiSupported = supported;
            self->m_wifiEnabled = enabled;
            self->m_wifiNetworks = netsOut;
            self->m_wifiScanning = false;
            if (!self->m_wifiConnectingSsid.isEmpty()) {
                for (const QVariant& v : netsOut) {
                    const QVariantMap m = v.toMap();
                    if (m.value(QStringLiteral("connected")).toBool()
                        && (m.value(QStringLiteral("ssid")).toString() == self->m_wifiConnectingSsid
                            || m.value(QStringLiteral("profile")).toString() == self->m_wifiConnectingSsid)) {
                        self->m_wifiConnectingSsid.clear();
                        self->m_wifiStatusText.clear();
                        break;
                    }
                }
            }
            self->m_wifiBusy.store(false);
            emit self->wifiChanged();
        }, Qt::QueuedConnection);
    }).detach();
#endif
}

void SystemControlService::toggleWifi()
{
#ifdef Q_OS_WIN
    const int nextState = m_wifiEnabled ? 2 /*Off*/ : 1 /*On*/;
    m_wifiEnabled = (nextState == 1);
    if (!m_wifiEnabled) {
        m_wifiNetworks.clear();
        m_wifiConnectingSsid.clear();
        m_wifiStatusText.clear();
    }
    emit wifiChanged();

    QPointer<SystemControlService> self(this);
    std::thread([self, nextState]() {
        if (!WinRtRadio::setRadioState(1 /*WiFi*/, nextState)) {
            HMODULE mod = LoadLibraryW(L"wlanapi.dll");
            if (mod) {
                using FnOpen = DWORD(WINAPI*)(DWORD, PVOID, PDWORD, PHANDLE);
                using FnClose = DWORD(WINAPI*)(HANDLE, PVOID);
                using FnEnum = DWORD(WINAPI*)(HANDLE, PVOID, WlanIfaceInfoList**);
                using FnFree = void(WINAPI*)(PVOID);
                using FnSet = DWORD(WINAPI*)(HANDLE, const GUID*, int, DWORD, PVOID, PVOID);

                auto pOpen = reinterpret_cast<FnOpen>(GetProcAddress(mod, "WlanOpenHandle"));
                auto pClose = reinterpret_cast<FnClose>(GetProcAddress(mod, "WlanCloseHandle"));
                auto pEnum = reinterpret_cast<FnEnum>(GetProcAddress(mod, "WlanEnumInterfaces"));
                auto pFree = reinterpret_cast<FnFree>(GetProcAddress(mod, "WlanFreeMemory"));
                auto pSet = reinterpret_cast<FnSet>(GetProcAddress(mod, "WlanSetInterface"));
                if (pOpen && pClose && pEnum && pFree && pSet) {
                    DWORD negVer = 0;
                    HANDLE hClient = nullptr;
                    if (pOpen(2, nullptr, &negVer, &hClient) == ERROR_SUCCESS && hClient) {
                        WlanIfaceInfoList* ifList = nullptr;
                        if (pEnum(hClient, nullptr, &ifList) == ERROR_SUCCESS && ifList && ifList->dwNumberOfItems > 0) {
                            const GUID guid = ifList->InterfaceInfo[0].InterfaceGuid;
                            WlanPhyRadioState prs{};
                            prs.dwPhyIndex = 0;
                            prs.dot11SoftwareRadioState = static_cast<DWORD>(nextState);
                            pSet(hClient, &guid, 7 /*wlan_intf_opcode_radio_state*/, sizeof(prs), &prs, nullptr);
                            pFree(ifList);
                        }
                        pClose(hClient, nullptr);
                    }
                }
            }
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self, nextState]() {
            if (!self)
                return;
            self->refreshWifi();
            if (nextState == 1)
                QTimer::singleShot(900, self, &SystemControlService::refreshWifi);
        }, Qt::QueuedConnection);
    }).detach();
#endif
}

void SystemControlService::connectWifi(const QString& ssid)
{
#ifdef Q_OS_WIN
    if (ssid.isEmpty())
        return;
    m_wifiConnectingSsid = ssid;
    m_wifiStatusText = QStringLiteral("Đang kết nối tới %1...").arg(ssid);
    emit wifiChanged();

    QPointer<SystemControlService> self(this);
    std::thread([self, ssid]() {
        bool ok = false;
        HMODULE mod = LoadLibraryW(L"wlanapi.dll");
        if (mod) {
            using FnOpen = DWORD(WINAPI*)(DWORD, PVOID, PDWORD, PHANDLE);
            using FnClose = DWORD(WINAPI*)(HANDLE, PVOID);
            using FnEnum = DWORD(WINAPI*)(HANDLE, PVOID, WlanIfaceInfoList**);
            using FnFree = void(WINAPI*)(PVOID);
            using FnConnect = DWORD(WINAPI*)(HANDLE, const GUID*, const WlanConnParams*, PVOID);

            auto pOpen = reinterpret_cast<FnOpen>(GetProcAddress(mod, "WlanOpenHandle"));
            auto pClose = reinterpret_cast<FnClose>(GetProcAddress(mod, "WlanCloseHandle"));
            auto pEnum = reinterpret_cast<FnEnum>(GetProcAddress(mod, "WlanEnumInterfaces"));
            auto pFree = reinterpret_cast<FnFree>(GetProcAddress(mod, "WlanFreeMemory"));
            auto pConn = reinterpret_cast<FnConnect>(GetProcAddress(mod, "WlanConnect"));
            if (pOpen && pClose && pEnum && pFree && pConn) {
                DWORD negVer = 0;
                HANDLE hClient = nullptr;
                if (pOpen(2, nullptr, &negVer, &hClient) == ERROR_SUCCESS && hClient) {
                    WlanIfaceInfoList* ifList = nullptr;
                    if (pEnum(hClient, nullptr, &ifList) == ERROR_SUCCESS && ifList && ifList->dwNumberOfItems > 0) {
                        const GUID guid = ifList->InterfaceInfo[0].InterfaceGuid;
                        const std::wstring wProfile = ssid.toStdWString();
                        WlanConnParams cp{};
                        cp.wlanConnectionMode = 0; // wlan_connection_mode_profile
                        cp.strProfile = wProfile.c_str();
                        cp.dot11BssType = 1; // dot11_BSS_type_infrastructure
                        ok = (pConn(hClient, &guid, &cp, nullptr) == ERROR_SUCCESS);
                        pFree(ifList);
                    }
                    pClose(hClient, nullptr);
                }
            }
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self, ssid, ok]() {
            if (!self)
                return;
            if (!ok) {
                self->m_wifiConnectingSsid.clear();
                self->m_wifiStatusText = QStringLiteral("Không thể kết nối tới %1").arg(ssid);
                emit self->wifiChanged();
                return;
            }
            self->refreshWifi();
            QTimer::singleShot(1500, self, &SystemControlService::refreshWifi);
            QTimer::singleShot(3500, self, &SystemControlService::refreshWifi);
            QTimer::singleShot(4500, self, [self, ssid]() {
                if (self && self->m_wifiConnectingSsid == ssid) {
                    self->m_wifiConnectingSsid.clear();
                    self->m_wifiStatusText.clear();
                    emit self->wifiChanged();
                }
            });
        }, Qt::QueuedConnection);
    }).detach();
#else
    Q_UNUSED(ssid);
#endif
}

void SystemControlService::connectWifiWithPassword(const QString& ssid, const QString& password)
{
#ifdef Q_OS_WIN
    if (ssid.isEmpty())
        return;
    m_wifiConnectingSsid = ssid;
    m_wifiStatusText = QStringLiteral("Đang kết nối tới %1...").arg(ssid);
    emit wifiChanged();

    auto xmlEscape = [](QString s) {
        s.replace(QLatin1Char('&'), QStringLiteral("&amp;"));
        s.replace(QLatin1Char('<'), QStringLiteral("&lt;"));
        s.replace(QLatin1Char('>'), QStringLiteral("&gt;"));
        s.replace(QLatin1Char('"'), QStringLiteral("&quot;"));
        s.replace(QLatin1Char('\''), QStringLiteral("&apos;"));
        return s;
    };

    const QString escSsid = xmlEscape(ssid);
    const QString escPass = xmlEscape(password);
    const QString hexSsid = QString::fromLatin1(ssid.toUtf8().toHex().toUpper());
    const QString xmlProfile = password.isEmpty()
        ? QStringLiteral(
            "<?xml version=\"1.0\"?>"
            "<WLANProfile xmlns=\"http://www.microsoft.com/networking/WLAN/profile/v1\">"
            "<name>%1</name>"
            "<SSIDConfig><SSID><hex>%2</hex><name>%1</name></SSID></SSIDConfig>"
            "<connectionType>ESS</connectionType><connectionMode>auto</connectionMode>"
            "<MSM><security><authEncryption>"
            "<authentication>open</authentication><encryption>none</encryption><useOneX>false</useOneX>"
            "</authEncryption></security></MSM>"
            "</WLANProfile>").arg(escSsid, hexSsid)
        : QStringLiteral(
            "<?xml version=\"1.0\"?>"
            "<WLANProfile xmlns=\"http://www.microsoft.com/networking/WLAN/profile/v1\">"
            "<name>%1</name>"
            "<SSIDConfig><SSID><hex>%2</hex><name>%1</name></SSID></SSIDConfig>"
            "<connectionType>ESS</connectionType><connectionMode>auto</connectionMode>"
            "<MSM><security><authEncryption>"
            "<authentication>WPA2PSK</authentication><encryption>AES</encryption><useOneX>false</useOneX>"
            "</authEncryption><sharedKey>"
            "<keyType>passPhrase</keyType><protected>false</protected><keyMaterial>%3</keyMaterial>"
            "</sharedKey></security></MSM>"
            "</WLANProfile>").arg(escSsid, hexSsid, escPass);

    QPointer<SystemControlService> self(this);
    std::thread([self, ssid, xmlProfile]() {
        bool ok = false;
        QString errMsg = QStringLiteral("Không thể kết nối tới %1").arg(ssid);
        HMODULE mod = LoadLibraryW(L"wlanapi.dll");
        if (mod) {
            using FnOpen = DWORD(WINAPI*)(DWORD, PVOID, PDWORD, PHANDLE);
            using FnClose = DWORD(WINAPI*)(HANDLE, PVOID);
            using FnEnum = DWORD(WINAPI*)(HANDLE, PVOID, WlanIfaceInfoList**);
            using FnFree = void(WINAPI*)(PVOID);
            using FnSetProf = DWORD(WINAPI*)(HANDLE, const GUID*, DWORD, LPCWSTR, LPCWSTR, BOOL, PVOID, DWORD*);
            using FnConnect = DWORD(WINAPI*)(HANDLE, const GUID*, const WlanConnParams*, PVOID);

            auto pOpen = reinterpret_cast<FnOpen>(GetProcAddress(mod, "WlanOpenHandle"));
            auto pClose = reinterpret_cast<FnClose>(GetProcAddress(mod, "WlanCloseHandle"));
            auto pEnum = reinterpret_cast<FnEnum>(GetProcAddress(mod, "WlanEnumInterfaces"));
            auto pFree = reinterpret_cast<FnFree>(GetProcAddress(mod, "WlanFreeMemory"));
            auto pSetProf = reinterpret_cast<FnSetProf>(GetProcAddress(mod, "WlanSetProfile"));
            auto pConn = reinterpret_cast<FnConnect>(GetProcAddress(mod, "WlanConnect"));
            if (pOpen && pClose && pEnum && pFree && pSetProf && pConn) {
                DWORD negVer = 0;
                HANDLE hClient = nullptr;
                if (pOpen(2, nullptr, &negVer, &hClient) == ERROR_SUCCESS && hClient) {
                    WlanIfaceInfoList* ifList = nullptr;
                    if (pEnum(hClient, nullptr, &ifList) == ERROR_SUCCESS && ifList && ifList->dwNumberOfItems > 0) {
                        const GUID guid = ifList->InterfaceInfo[0].InterfaceGuid;
                        const std::wstring wXml = xmlProfile.toStdWString();
                        DWORD reasonCode = 0;
                        const DWORD profRes = pSetProf(hClient, &guid, 0, wXml.c_str(), nullptr, TRUE, nullptr, &reasonCode);
                        if (profRes == ERROR_SUCCESS) {
                            const std::wstring wProfile = ssid.toStdWString();
                            WlanConnParams cp{};
                            cp.wlanConnectionMode = 0; // wlan_connection_mode_profile
                            cp.strProfile = wProfile.c_str();
                            cp.dot11BssType = 1; // dot11_BSS_type_infrastructure
                            if (pConn(hClient, &guid, &cp, nullptr) == ERROR_SUCCESS)
                                ok = true;
                        } else {
                            errMsg = QStringLiteral("Mật khẩu Wi-Fi không đúng hoặc không khớp bảo mật");
                        }
                        pFree(ifList);
                    }
                    pClose(hClient, nullptr);
                }
            }
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self, ssid, ok, errMsg]() {
            if (!self)
                return;
            if (!ok) {
                self->m_wifiConnectingSsid.clear();
                self->m_wifiStatusText = errMsg;
                emit self->wifiChanged();
                return;
            }
            self->refreshWifi();
            QTimer::singleShot(1800, self, &SystemControlService::refreshWifi);
            QTimer::singleShot(4000, self, &SystemControlService::refreshWifi);
            QTimer::singleShot(5000, self, [self, ssid]() {
                if (self && self->m_wifiConnectingSsid == ssid) {
                    self->m_wifiConnectingSsid.clear();
                    self->m_wifiStatusText.clear();
                    emit self->wifiChanged();
                }
            });
        }, Qt::QueuedConnection);
    }).detach();
#else
    Q_UNUSED(ssid);
    Q_UNUSED(password);
#endif
}

void SystemControlService::forgetWifi(const QString& profileName)
{
#ifdef Q_OS_WIN
    if (profileName.isEmpty())
        return;
    m_wifiStatusText = QStringLiteral("Đang quên mạng %1...").arg(profileName);
    emit wifiChanged();

    QPointer<SystemControlService> self(this);
    std::thread([self, profileName]() {
        bool ok = false;
        HMODULE mod = LoadLibraryW(L"wlanapi.dll");
        if (mod) {
            using FnOpen = DWORD(WINAPI*)(DWORD, PVOID, PDWORD, PHANDLE);
            using FnClose = DWORD(WINAPI*)(HANDLE, PVOID);
            using FnEnum = DWORD(WINAPI*)(HANDLE, PVOID, WlanIfaceInfoList**);
            using FnFree = void(WINAPI*)(PVOID);
            using FnDelProf = DWORD(WINAPI*)(HANDLE, const GUID*, LPCWSTR, PVOID);

            auto pOpen = reinterpret_cast<FnOpen>(GetProcAddress(mod, "WlanOpenHandle"));
            auto pClose = reinterpret_cast<FnClose>(GetProcAddress(mod, "WlanCloseHandle"));
            auto pEnum = reinterpret_cast<FnEnum>(GetProcAddress(mod, "WlanEnumInterfaces"));
            auto pFree = reinterpret_cast<FnFree>(GetProcAddress(mod, "WlanFreeMemory"));
            auto pDelProf = reinterpret_cast<FnDelProf>(GetProcAddress(mod, "WlanDeleteProfile"));
            if (pOpen && pClose && pEnum && pFree && pDelProf) {
                DWORD negVer = 0;
                HANDLE hClient = nullptr;
                if (pOpen(2, nullptr, &negVer, &hClient) == ERROR_SUCCESS && hClient) {
                    WlanIfaceInfoList* ifList = nullptr;
                    if (pEnum(hClient, nullptr, &ifList) == ERROR_SUCCESS && ifList && ifList->dwNumberOfItems > 0) {
                        const GUID guid = ifList->InterfaceInfo[0].InterfaceGuid;
                        const std::wstring wProf = profileName.toStdWString();
                        ok = (pDelProf(hClient, &guid, wProf.c_str(), nullptr) == ERROR_SUCCESS);
                        pFree(ifList);
                    }
                    pClose(hClient, nullptr);
                }
            }
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self, profileName, ok]() {
            if (!self)
                return;
            self->m_wifiStatusText = ok
                ? QStringLiteral("Đã quên mạng %1").arg(profileName)
                : QStringLiteral("Không thể quên mạng %1").arg(profileName);
            self->refreshWifi();
            QTimer::singleShot(2500, self, [self]() {
                if (self && self->m_wifiStatusText.startsWith(QStringLiteral("Đã quên mạng "))) {
                    self->m_wifiStatusText.clear();
                    emit self->wifiChanged();
                }
            });
        }, Qt::QueuedConnection);
    }).detach();
#else
    Q_UNUSED(profileName);
#endif
}

void SystemControlService::forgetBluetooth(const QString& addressStr)
{
#ifdef Q_OS_WIN
    bool okParse = false;
    const ULONGLONG addr = addressStr.toULongLong(&okParse);
    if (!okParse || addr == 0)
        return;

    QPointer<SystemControlService> self(this);
    std::thread([self, addr]() {
        HMODULE mod = LoadLibraryW(L"bthprops.cpl");
        if (!mod)
            mod = LoadLibraryW(L"BluetoothAPIs.dll");
        if (mod) {
            using FnRemoveDev = DWORD(WINAPI*)(const ULONGLONG*);
            auto pRemove = reinterpret_cast<FnRemoveDev>(GetProcAddress(mod, "BluetoothRemoveDevice"));
            if (pRemove)
                pRemove(&addr);
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self]() {
            if (!self)
                return;
            self->refreshBluetooth();
        }, Qt::QueuedConnection);
    }).detach();
#else
    Q_UNUSED(addressStr);
#endif
}

void SystemControlService::openAddDeviceDialog()
{
#ifdef Q_OS_WIN
    const INT_PTR res = reinterpret_cast<INT_PTR>(
        ShellExecuteW(nullptr, L"open", L"ms-settings-connectabledevices:devicediscovery", nullptr, nullptr, SW_SHOWNORMAL));
    if (res <= 32)
        openSettings(QStringLiteral("ms-settings:bluetooth"));
#endif
}

void SystemControlService::refreshBluetooth()
{
    refreshBluetoothInternal(false);
}

void SystemControlService::scanBluetooth()
{
    refreshBluetoothInternal(true);
}

void SystemControlService::refreshBluetoothInternal(bool activeInquiry)
{
#ifdef Q_OS_WIN
    if (m_btBusy.exchange(true))
        return;

    m_btScanning = activeInquiry;
    emit bluetoothChanged();

    QPointer<SystemControlService> self(this);
    std::thread([self, activeInquiry]() {
        bool supported = false;
        bool enabled = false;
        QVariantList devicesOut;

        bool rtSupported = false;
        bool rtEnabled = false;
        if (WinRtRadio::queryRadio(3 /*Bluetooth*/, rtSupported, rtEnabled) && rtSupported) {
            supported = true;
            enabled = rtEnabled;
        }

        HMODULE mod = LoadLibraryW(L"bthprops.cpl");
        if (!mod)
            mod = LoadLibraryW(L"BluetoothAPIs.dll");
        if (mod) {
            using FnFindFirstRadio = HANDLE(WINAPI*)(const BthRadioParams*, HANDLE*);
            using FnFindRadioClose = BOOL(WINAPI*)(HANDLE);
            using FnIsConn = BOOL(WINAPI*)(HANDLE);
            using FnFindFirstDev = HANDLE(WINAPI*)(const BthDeviceSearchParams*, BthDeviceInfo*);
            using FnFindNextDev = BOOL(WINAPI*)(HANDLE, BthDeviceInfo*);
            using FnFindDevClose = BOOL(WINAPI*)(HANDLE);

            auto pFirstRadio = reinterpret_cast<FnFindFirstRadio>(GetProcAddress(mod, "BluetoothFindFirstRadio"));
            auto pCloseRadio = reinterpret_cast<FnFindRadioClose>(GetProcAddress(mod, "BluetoothFindRadioClose"));
            auto pIsConn = reinterpret_cast<FnIsConn>(GetProcAddress(mod, "BluetoothIsConnectable"));
            auto pFirstDev = reinterpret_cast<FnFindFirstDev>(GetProcAddress(mod, "BluetoothFindFirstDevice"));
            auto pNextDev = reinterpret_cast<FnFindNextDev>(GetProcAddress(mod, "BluetoothFindNextDevice"));
            auto pCloseDev = reinterpret_cast<FnFindDevClose>(GetProcAddress(mod, "BluetoothFindDeviceClose"));

            if (!rtSupported && pFirstRadio && pCloseRadio) {
                BthRadioParams rp{ sizeof(BthRadioParams) };
                HANDLE hRadio = nullptr;
                HANDLE hFind = pFirstRadio(&rp, &hRadio);
                if (hFind) {
                    supported = true;
                    if (hRadio) {
                        enabled = pIsConn ? (pIsConn(hRadio) != FALSE) : true;
                        CloseHandle(hRadio);
                    }
                    pCloseRadio(hFind);
                }
            }

            if (supported && enabled && pFirstDev && pNextDev && pCloseDev) {
                BthDeviceSearchParams sp{};
                sp.dwSize = sizeof(sp);
                sp.fReturnAuthenticated = TRUE;
                sp.fReturnRemembered = TRUE;
                sp.fReturnConnected = TRUE;
                sp.fReturnUnknown = activeInquiry ? TRUE : FALSE;
                sp.fIssueInquiry = activeInquiry ? TRUE : FALSE;
                sp.cTimeoutMultiplier = activeInquiry ? 2 : 0;
                BthDeviceInfo di{};
                di.dwSize = sizeof(di);
                HANDLE hDev = pFirstDev(&sp, &di);
                if (hDev) {
                    QVariantList connectedList;
                    QVariantList pairedList;
                    QVariantList nearbyList;
                    QSet<QString> seenNames;
                    do {
                        const QString name = QString::fromWCharArray(di.szName).trimmed();
                        if (!name.isEmpty() && !seenNames.contains(name)) {
                            seenNames.insert(name);
                            const bool isConnected = (di.fConnected != FALSE);
                            const bool isPaired = (di.fAuthenticated != FALSE) || (di.fRemembered != FALSE);
                            QVariantMap m;
                            m.insert(QStringLiteral("name"), name);
                            m.insert(QStringLiteral("connected"), isConnected);
                            m.insert(QStringLiteral("paired"), isPaired);
                            m.insert(QStringLiteral("address"), QString::number(di.Address));
                            if (isConnected)
                                connectedList.append(m);
                            else if (isPaired)
                                pairedList.append(m);
                            else
                                nearbyList.append(m);
                        }
                        di.dwSize = sizeof(di);
                    } while (pNextDev(hDev, &di));
                    pCloseDev(hDev);
                    devicesOut.append(connectedList);
                    devicesOut.append(pairedList);
                    devicesOut.append(nearbyList);
                }
            }
        }

        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self, supported, enabled, devicesOut]() {
            if (!self)
                return;
            self->m_bluetoothSupported = supported;
            self->m_bluetoothEnabled = enabled;
            self->m_bluetoothDevices = devicesOut;
            self->m_btScanning = false;
            self->m_btBusy.store(false);
            emit self->bluetoothChanged();
        }, Qt::QueuedConnection);
    }).detach();
#else
    Q_UNUSED(activeInquiry);
#endif
}

void SystemControlService::toggleBluetooth()
{
#ifdef Q_OS_WIN
    const int nextState = m_bluetoothEnabled ? 2 /*Off*/ : 1 /*On*/;
    m_bluetoothEnabled = (nextState == 1);
    if (!m_bluetoothEnabled)
        m_bluetoothDevices.clear();
    emit bluetoothChanged();

    QPointer<SystemControlService> self(this);
    std::thread([self, nextState]() {
        if (!WinRtRadio::setRadioState(3 /*Bluetooth*/, nextState)) {
            HMODULE mod = LoadLibraryW(L"bthprops.cpl");
            if (!mod)
                mod = LoadLibraryW(L"BluetoothAPIs.dll");
            if (mod) {
                using FnFindFirstRadio = HANDLE(WINAPI*)(const BthRadioParams*, HANDLE*);
                using FnFindRadioClose = BOOL(WINAPI*)(HANDLE);
                using FnEnIn = BOOL(WINAPI*)(HANDLE, BOOL);
                using FnEnDisc = BOOL(WINAPI*)(HANDLE, BOOL);
                auto pFirstRadio = reinterpret_cast<FnFindFirstRadio>(GetProcAddress(mod, "BluetoothFindFirstRadio"));
                auto pCloseRadio = reinterpret_cast<FnFindRadioClose>(GetProcAddress(mod, "BluetoothFindRadioClose"));
                auto pEnIn = reinterpret_cast<FnEnIn>(GetProcAddress(mod, "BluetoothEnableIncomingConnections"));
                auto pEnDisc = reinterpret_cast<FnEnDisc>(GetProcAddress(mod, "BluetoothEnableDiscovery"));
                if (pFirstRadio && pCloseRadio) {
                    BthRadioParams rp{ sizeof(BthRadioParams) };
                    HANDLE hRadio = nullptr;
                    HANDLE hFind = pFirstRadio(&rp, &hRadio);
                    if (hFind) {
                        if (hRadio) {
                            const BOOL nextOn = (nextState == 1) ? TRUE : FALSE;
                            if (pEnDisc) pEnDisc(hRadio, nextOn);
                            if (pEnIn) pEnIn(hRadio, nextOn);
                            CloseHandle(hRadio);
                        }
                        pCloseRadio(hFind);
                    }
                }
            }
        }
        if (!self)
            return;
        QMetaObject::invokeMethod(self, [self, nextState]() {
            if (!self)
                return;
            self->refreshBluetooth();
            if (nextState == 1)
                QTimer::singleShot(450, self, &SystemControlService::refreshBluetooth);
        }, Qt::QueuedConnection);
    }).detach();
#endif
}

void SystemControlService::setNetSpeedActive(bool active)
{
#ifdef Q_OS_WIN
    if (m_netSpeedActive == active)
        return;
    m_netSpeedActive = active;
    if (active) {
        m_hasNetBaseline = false;
        sampleNetSpeed();
        m_netSpeedTimer.start();
    } else {
        m_netSpeedTimer.stop();
        m_hasNetBaseline = false;
        if (!qFuzzyIsNull(m_downloadBps) || !qFuzzyIsNull(m_uploadBps)) {
            m_downloadBps = 0.0;
            m_uploadBps = 0.0;
            emit netSpeedChanged();
        }
    }
#else
    Q_UNUSED(active);
#endif
}

void SystemControlService::sampleNetSpeed()
{
#ifdef Q_OS_WIN
    PMIB_IF_TABLE2 table = nullptr;
    if (GetIfTable2(&table) != NO_ERROR || !table)
        return;

    quint64 totalRx = 0;
    quint64 totalTx = 0;
    for (ULONG i = 0; i < table->NumEntries; ++i) {
        const MIB_IF_ROW2& row = table->Table[i];
        if (row.Type == IF_TYPE_SOFTWARE_LOOPBACK)
            continue;
        if (row.Type != IF_TYPE_ETHERNET_CSMACD && row.Type != IF_TYPE_IEEE80211)
            continue;
        if (row.MediaConnectState != MediaConnectStateConnected || row.OperStatus != IfOperStatusUp)
            continue;
        if (row.InterfaceAndOperStatusFlags.FilterInterface)
            continue;

        const QString desc = QString::fromWCharArray(row.Description).toLower();
        if (desc.contains(QStringLiteral("vmware"))
            || desc.contains(QStringLiteral("virtualbox"))
            || desc.contains(QStringLiteral("vethernet"))
            || desc.contains(QStringLiteral("hyper-v"))
            || desc.contains(QStringLiteral("tailscale"))
            || desc.contains(QStringLiteral("radmin"))
            || desc.contains(QStringLiteral("zerotier"))
            || desc.contains(QStringLiteral("hamachi"))
            || desc.contains(QStringLiteral("wireguard"))
            || desc.contains(QStringLiteral("openvpn"))
            || desc.contains(QStringLiteral("wintun"))
            || desc.contains(QStringLiteral("loopback"))
            || desc.contains(QStringLiteral("qos"))
            || desc.contains(QStringLiteral("lightweight filter"))
            || desc.contains(QStringLiteral("wfp"))
            || desc.contains(QStringLiteral("npcap"))) {
            continue;
        }
        totalRx += static_cast<quint64>(row.InOctets);
        totalTx += static_cast<quint64>(row.OutOctets);
    }
    FreeMibTable(table);

    if (!m_hasNetBaseline) {
        m_prevRxBytes = totalRx;
        m_prevTxBytes = totalTx;
        m_netElapsed.restart();
        m_hasNetBaseline = true;
        return;
    }

    const qint64 elapsedMs = m_netElapsed.restart();
    if (elapsedMs <= 0)
        return;

    const double sec = static_cast<double>(elapsedMs) / 1000.0;
    const qreal nextDl = (totalRx >= m_prevRxBytes) ? static_cast<qreal>(totalRx - m_prevRxBytes) / sec : 0.0;
    const qreal nextUl = (totalTx >= m_prevTxBytes) ? static_cast<qreal>(totalTx - m_prevTxBytes) / sec : 0.0;
    m_prevRxBytes = totalRx;
    m_prevTxBytes = totalTx;

    if (!qFuzzyCompare(nextDl + 1.0, m_downloadBps + 1.0)
        || !qFuzzyCompare(nextUl + 1.0, m_uploadBps + 1.0)) {
        m_downloadBps = nextDl;
        m_uploadBps = nextUl;
        emit netSpeedChanged();
    }
#endif
}

void SystemControlService::toggleKeepAwake()
{
#ifdef Q_OS_WIN
    const bool next = !m_keepAwake;
    const EXECUTION_STATE flags = next
        ? (ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED)
        : ES_CONTINUOUS;
    if (SetThreadExecutionState(flags) != 0) {
        m_keepAwake = next;
        emit keepAwakeChanged();
    }
#endif
}

void SystemControlService::applyStockOsdSuppression(bool on)
{
#ifdef Q_OS_WIN
    s_suppressStockOsd.store(on, std::memory_order_release);
    if (on) {
        if (!s_osdWinEventHook) {
            s_osdWinEventHook = SetWinEventHook(
                EVENT_OBJECT_SHOW, EVENT_OBJECT_SHOW,
                nullptr, osdWinEventProc, 0, 0,
                WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
        }
        if (!s_osdUncloakHook) {
            s_osdUncloakHook = SetWinEventHook(
                EVENT_OBJECT_UNCLOAKED, EVENT_OBJECT_UNCLOAKED,
                nullptr, osdWinEventProc, 0, 0,
                WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
        }
        EnumWindows(hideExistingStockOsdProc, 0);
    } else {
        if (s_osdWinEventHook) {
            UnhookWinEvent(s_osdWinEventHook);
            s_osdWinEventHook = nullptr;
        }
        if (s_osdUncloakHook) {
            UnhookWinEvent(s_osdUncloakHook);
            s_osdUncloakHook = nullptr;
        }
    }
#else
    Q_UNUSED(on);
#endif
}

void SystemControlService::setSuppressStockOsd(bool on)
{
    if (m_suppressStockOsd == on)
        return;
    m_suppressStockOsd = on;
    if (!m_paused)
        applyStockOsdSuppression(on);
    emit suppressStockOsdChanged();
}

void SystemControlService::hideStockOsdIfActive()
{
#ifdef Q_OS_WIN
    if (m_suppressStockOsd)
        EnumWindows(hideExistingStockOsdProc, 0);
#endif
}

#ifdef Q_OS_WIN
namespace {
QString quoteWinArg(const QString& arg)
{
    if (!arg.isEmpty() && !arg.contains(QLatin1Char(' ')) && !arg.contains(QLatin1Char('\t'))
        && !arg.contains(QLatin1Char('"'))) {
        return arg;
    }
    QString out = QStringLiteral("\"");
    int bs = 0;
    for (QChar ch : arg) {
        if (ch == QLatin1Char('\\')) {
            ++bs;
        } else if (ch == QLatin1Char('"')) {
            out.append(QString(bs * 2 + 1, QLatin1Char('\\')));
            out.append(QLatin1Char('"'));
            bs = 0;
        } else {
            out.append(QString(bs, QLatin1Char('\\')));
            out.append(ch);
            bs = 0;
        }
    }
    out.append(QString(bs * 2, QLatin1Char('\\')));
    out.append(QLatin1Char('"'));
    return out;
}

int runSchtasksHidden(const QStringList& args, QByteArray* stdOut = nullptr, int timeoutMs = 4000)
{
    QString cmdLine = QStringLiteral("schtasks.exe");
    for (const QString& a : args)
        cmdLine += QLatin1Char(' ') + quoteWinArg(a);

    HANDLE readPipe = nullptr;
    HANDLE writePipe = nullptr;
    SECURITY_ATTRIBUTES sa{};
    sa.nLength = sizeof(sa);
    sa.bInheritHandle = TRUE;

    STARTUPINFOW si{};
    si.cb = sizeof(si);
    si.dwFlags = STARTF_USESHOWWINDOW;
    si.wShowWindow = SW_HIDE;

    if (stdOut) {
        stdOut->clear();
        if (CreatePipe(&readPipe, &writePipe, &sa, 0)) {
            SetHandleInformation(readPipe, HANDLE_FLAG_INHERIT, 0);
            si.dwFlags |= STARTF_USESTDHANDLES;
            si.hStdOutput = writePipe;
            si.hStdError = writePipe;
            si.hStdInput = nullptr;
        }
    }

    PROCESS_INFORMATION pi{};
    std::wstring cmdBuf = cmdLine.toStdWString();
    const BOOL ok = CreateProcessW(
        nullptr,
        cmdBuf.data(),
        nullptr,
        nullptr,
        stdOut && writePipe ? TRUE : FALSE,
        CREATE_NO_WINDOW,
        nullptr,
        nullptr,
        &si,
        &pi);

    if (writePipe) {
        CloseHandle(writePipe);
        writePipe = nullptr;
    }

    if (!ok) {
        if (readPipe)
            CloseHandle(readPipe);
        return -1;
    }

    QElapsedTimer timer;
    timer.start();
    DWORD exitCode = 1;
    bool exited = false;
    while (true) {
        if (readPipe) {
            DWORD avail = 0;
            while (PeekNamedPipe(readPipe, nullptr, 0, nullptr, &avail, nullptr) && avail > 0) {
                char buf[2048];
                DWORD got = 0;
                if (!ReadFile(readPipe, buf, sizeof(buf), &got, nullptr) || got == 0)
                    break;
                if (stdOut)
                    stdOut->append(buf, static_cast<int>(got));
            }
        }
        const DWORD waitRes = WaitForSingleObject(pi.hProcess, 40);
        if (waitRes == WAIT_OBJECT_0) {
            exited = true;
            break;
        }
        if (timer.elapsed() >= timeoutMs)
            break;
    }

    if (readPipe) {
        DWORD avail = 0;
        while (PeekNamedPipe(readPipe, nullptr, 0, nullptr, &avail, nullptr) && avail > 0) {
            char buf[2048];
            DWORD got = 0;
            if (!ReadFile(readPipe, buf, sizeof(buf), &got, nullptr) || got == 0)
                break;
            if (stdOut)
                stdOut->append(buf, static_cast<int>(got));
        }
        CloseHandle(readPipe);
    }

    if (exited) {
        GetExitCodeProcess(pi.hProcess, &exitCode);
    } else {
        TerminateProcess(pi.hProcess, 1);
        exitCode = 1;
    }
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return static_cast<int>(exitCode);
}

QString decodeSchtasksXml(const QByteArray& raw)
{
    if (raw.size() >= 2 && static_cast<unsigned char>(raw.at(0)) == 0xFF
        && static_cast<unsigned char>(raw.at(1)) == 0xFE) {
        const int chars = (raw.size() - 2) / 2;
        return QString::fromUtf16(reinterpret_cast<const char16_t*>(raw.constData() + 2), chars);
    }
    if (raw.size() >= 4 && raw.at(1) == '\0' && raw.at(3) == '\0') {
        return QString::fromUtf16(reinterpret_cast<const char16_t*>(raw.constData()), raw.size() / 2);
    }
    return QString::fromUtf8(raw);
}

QString escapeXmlText(const QString& s)
{
    QString out = s;
    out.replace(QLatin1Char('&'), QStringLiteral("&amp;"));
    out.replace(QLatin1Char('<'), QStringLiteral("&lt;"));
    out.replace(QLatin1Char('>'), QStringLiteral("&gt;"));
    out.replace(QLatin1Char('"'), QStringLiteral("&quot;"));
    out.replace(QLatin1Char('\''), QStringLiteral("&apos;"));
    return out;
}

QString unescapeXmlText(const QString& s)
{
    QString out = s;
    out.replace(QStringLiteral("&apos;"), QStringLiteral("'"));
    out.replace(QStringLiteral("&quot;"), QStringLiteral("\""));
    out.replace(QStringLiteral("&gt;"), QStringLiteral(">"));
    out.replace(QStringLiteral("&lt;"), QStringLiteral("<"));
    out.replace(QStringLiteral("&amp;"), QStringLiteral("&"));
    return out;
}

bool createStartupScheduledTask(const QString& exeNative, bool highestLevel)
{
    const QString workDir = QDir::toNativeSeparators(QFileInfo(exeNative).absolutePath());
    const QString runLevel = highestLevel
        ? QStringLiteral("HighestAvailable")
        : QStringLiteral("LeastPrivilege");

    const QString xml = QStringLiteral(
        "<?xml version=\"1.0\" encoding=\"UTF-16\"?>\r\n"
        "<Task version=\"1.2\" xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">\r\n"
        "  <Triggers>\r\n"
        "    <LogonTrigger>\r\n"
        "      <Enabled>true</Enabled>\r\n"
        "      <Delay>PT2S</Delay>\r\n"
        "    </LogonTrigger>\r\n"
        "  </Triggers>\r\n"
        "  <Principals>\r\n"
        "    <Principal id=\"Author\">\r\n"
        "      <LogonType>InteractiveToken</LogonType>\r\n"
        "      <RunLevel>%1</RunLevel>\r\n"
        "    </Principal>\r\n"
        "  </Principals>\r\n"
        "  <Settings>\r\n"
        "    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>\r\n"
        "    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>\r\n"
        "    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>\r\n"
        "    <AllowHardTerminate>false</AllowHardTerminate>\r\n"
        "    <StartWhenAvailable>true</StartWhenAvailable>\r\n"
        "    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>\r\n"
        "    <AllowStartOnDemand>true</AllowStartOnDemand>\r\n"
        "    <Enabled>true</Enabled>\r\n"
        "    <Hidden>false</Hidden>\r\n"
        "    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>\r\n"
        "    <Priority>7</Priority>\r\n"
        "  </Settings>\r\n"
        "  <Actions Context=\"Author\">\r\n"
        "    <Exec>\r\n"
        "      <Command>%2</Command>\r\n"
        "      <WorkingDirectory>%3</WorkingDirectory>\r\n"
        "    </Exec>\r\n"
        "  </Actions>\r\n"
        "</Task>\r\n")
        .arg(runLevel, escapeXmlText(exeNative), escapeXmlText(workDir));

    const QString xmlPath = QDir::toNativeSeparators(
        QDir::tempPath() + QStringLiteral("/sekaidesk_autostart.xml"));
    {
        QFile f(xmlPath);
        if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
            return false;
        const quint16 bom = 0xFEFF;
        f.write(reinterpret_cast<const char*>(&bom), sizeof(bom));
        f.write(reinterpret_cast<const char*>(xml.utf16()),
                static_cast<qint64>(xml.size()) * sizeof(char16_t));
        f.close();
    }

    const int rc = runSchtasksHidden({
        QStringLiteral("/Create"),
        QStringLiteral("/TN"), QStringLiteral("SekaiDesk"),
        QStringLiteral("/XML"), xmlPath,
        QStringLiteral("/F")
    });
    QFile::remove(xmlPath);
    return rc == 0;
}

bool registerStartupTaskWithFallback(const QString& exeNative)
{
    if (createStartupScheduledTask(exeNative, true))
        return true;
    return createStartupScheduledTask(exeNative, false);
}

bool hasLegacyRunEntry()
{
    HKEY hKey = nullptr;
    bool exists = false;
    if (RegOpenKeyExW(HKEY_CURRENT_USER,
                      L"Software\\Microsoft\\Windows\\CurrentVersion\\Run",
                      0, KEY_QUERY_VALUE, &hKey) == ERROR_SUCCESS) {
        DWORD type = 0;
        DWORD bytes = 0;
        const LONG rc = RegQueryValueExW(hKey, L"SekaiDesk", nullptr, &type, nullptr, &bytes);
        exists = (rc == ERROR_SUCCESS && (type == REG_SZ || type == REG_EXPAND_SZ)
                  && bytes > sizeof(wchar_t));
        RegCloseKey(hKey);
    }
    return exists;
}

void deleteLegacyRunEntry()
{
    HKEY hKey = nullptr;
    if (RegOpenKeyExW(HKEY_CURRENT_USER,
                      L"Software\\Microsoft\\Windows\\CurrentVersion\\Run",
                      0, KEY_SET_VALUE, &hKey) == ERROR_SUCCESS) {
        RegDeleteValueW(hKey, L"SekaiDesk");
        RegCloseKey(hKey);
    }
}

void writeLegacyRunEntry(const QString& exeNative)
{
    HKEY hKey = nullptr;
    if (RegCreateKeyExW(HKEY_CURRENT_USER,
                        L"Software\\Microsoft\\Windows\\CurrentVersion\\Run",
                        0, nullptr, REG_OPTION_NON_VOLATILE,
                        KEY_SET_VALUE,
                        nullptr, &hKey, nullptr) == ERROR_SUCCESS) {
        const std::wstring cmd = L"\"" + exeNative.toStdWString() + L"\"";
        RegSetValueExW(hKey, L"SekaiDesk", 0, REG_SZ,
                       reinterpret_cast<const BYTE*>(cmd.c_str()),
                       static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t)));
        RegCloseKey(hKey);
    }
}
bool queryAndMigrateStartupTask(const QString& curExe)
{
    QByteArray xmlRaw;
    const int taskRc = runSchtasksHidden({
        QStringLiteral("/Query"),
        QStringLiteral("/TN"), QStringLiteral("SekaiDesk"),
        QStringLiteral("/XML")
    }, &xmlRaw);
    const bool taskExists = (taskRc == 0);
    const bool legacyRun = hasLegacyRunEntry();

    bool enabled = false;
    if (taskExists) {
        const QString xmlText = decodeSchtasksXml(xmlRaw);
        const int cmdStart = xmlText.indexOf(QStringLiteral("<Command>"), 0, Qt::CaseInsensitive);
        const int cmdEnd = (cmdStart >= 0)
            ? xmlText.indexOf(QStringLiteral("</Command>"), cmdStart + 9, Qt::CaseInsensitive)
            : -1;
        if (cmdStart >= 0 && cmdEnd > cmdStart + 9) {
            QString cmd = unescapeXmlText(xmlText.mid(cmdStart + 9, cmdEnd - (cmdStart + 9))).trimmed();
            if (cmd.size() >= 2 && cmd.startsWith(QLatin1Char('"')) && cmd.endsWith(QLatin1Char('"')))
                cmd = cmd.mid(1, cmd.size() - 2).trimmed();
            if (!cmd.isEmpty() && QDir::toNativeSeparators(cmd).compare(curExe, Qt::CaseInsensitive) != 0)
                registerStartupTaskWithFallback(curExe);
        }
        if (legacyRun)
            deleteLegacyRunEntry();
        enabled = true;
    } else if (legacyRun) {
        // Auto-migrate stale HKCU\...\Run entry (blocked by UAC on HighestAvailable apps) to Task Scheduler
        if (registerStartupTaskWithFallback(curExe))
            deleteLegacyRunEntry();
        else
            writeLegacyRunEntry(curExe);
        enabled = true;
    }
    return enabled;
}
} // namespace
#endif

void SystemControlService::readLaunchAtStartup()
{
#ifdef Q_OS_WIN
    if (m_startupChecked)
        return;
    m_startupChecked = true;

    const QString curExe = QDir::toNativeSeparators(
        QCoreApplication::applicationFilePath());
    const bool enabled = queryAndMigrateStartupTask(curExe);

    if (m_launchAtStartup != enabled) {
        m_launchAtStartup = enabled;
        emit launchAtStartupChanged();
    }
#endif
}

void SystemControlService::setLaunchAtStartup(bool on)
{
#ifdef Q_OS_WIN
    deleteLegacyRunEntry();
    const QString curExe = QDir::toNativeSeparators(
        QCoreApplication::applicationFilePath());

    if (on) {
        if (!registerStartupTaskWithFallback(curExe))
            writeLegacyRunEntry(curExe);
    } else {
        runSchtasksHidden({
            QStringLiteral("/Delete"),
            QStringLiteral("/TN"), QStringLiteral("SekaiDesk"),
            QStringLiteral("/F")
        });
    }

    m_startupChecked = false;
    readLaunchAtStartup();
#else
    Q_UNUSED(on);
#endif
}

void SystemControlService::toggleLaunchAtStartup()
{
    setLaunchAtStartup(!m_launchAtStartup);
}

bool SystemControlService::registerStartupForCurrentExe()
{
#ifdef Q_OS_WIN
    deleteLegacyRunEntry();
    const QString curExe = QDir::toNativeSeparators(
        QCoreApplication::applicationFilePath());
    if (registerStartupTaskWithFallback(curExe))
        return true;
    writeLegacyRunEntry(curExe);
    return true;
#else
    return false;
#endif
}

bool SystemControlService::unregisterStartupForCurrentExe()
{
#ifdef Q_OS_WIN
    deleteLegacyRunEntry();
    runSchtasksHidden({
        QStringLiteral("/Delete"),
        QStringLiteral("/TN"), QStringLiteral("SekaiDesk"),
        QStringLiteral("/F")
    });
    return true;
#else
    return false;
#endif
}
