/*
 * PROJECT:    LalaZip
 * FILE:       LalaZip.StatusBar.cpp
 * PURPOSE:    Implementation for the status bar of the file manager
 *
 * LICENSE:    The MIT License
 */

#include "LalaZip.StatusBar.h"

#include <CommCtrl.h>
#include <Uxtheme.h>
#include <vssym32.h>

#pragma comment(lib, "uxtheme.lib")

namespace
{
    static wchar_t const* const g_ClassName = L"LalaZip::StatusBar";

    struct StatusBar
    {
        HWND ListWindowHandle = nullptr;
        HFONT FontHandle = nullptr;
        UINT FontDpi = 0;
        std::vector<std::wstring> Parts;
    };

    static void RefreshFont(
        _Inout_ StatusBar& Context,
        _In_ UINT DpiValue)
    {
        if (Context.FontHandle && Context.FontDpi == DpiValue)
        {
            return;
        }
        if (Context.FontHandle)
        {
            ::DeleteObject(Context.FontHandle);
            Context.FontHandle = nullptr;
        }
        NONCLIENTMETRICSW Metrics = {};
        Metrics.cbSize = sizeof(NONCLIENTMETRICSW);
        if (::SystemParametersInfoForDpi(
            SPI_GETNONCLIENTMETRICS,
            sizeof(NONCLIENTMETRICSW),
            &Metrics,
            0,
            DpiValue))
        {
            Context.FontHandle = ::CreateFontIndirectW(&Metrics.lfStatusFont);
        }
        Context.FontDpi = DpiValue;
    }

    static bool IsHighContrast()
    {
        HIGHCONTRASTW HighContrast = {};
        HighContrast.cbSize = sizeof(HIGHCONTRASTW);
        return ::SystemParametersInfoW(
            SPI_GETHIGHCONTRAST,
            sizeof(HIGHCONTRASTW),
            &HighContrast,
            0) && (HighContrast.dwFlags & HCF_HIGHCONTRASTON);
    }

    static void Paint(
        _In_ HWND hWnd,
        _In_ HDC WindowDeviceContext,
        _Inout_ StatusBar& Context)
    {
        RECT ClientRect = {};
        ::GetClientRect(hWnd, &ClientRect);

        UINT DpiValue = ::GetDpiForWindow(hWnd);
        auto Scale = [&](int Value) -> int
        {
            return ::MulDiv(Value, DpiValue, USER_DEFAULT_SCREEN_DPI);
        };
        ::RefreshFont(Context, DpiValue);

        // The bar is a part of the window frame, so every pixel needs an alpha
        // value for showing the backdrop of the window.
        BP_PAINTPARAMS PaintParameters = {};
        PaintParameters.cbSize = sizeof(BP_PAINTPARAMS);
        PaintParameters.dwFlags = BPPF_ERASE;
        HDC DeviceContext = nullptr;
        HPAINTBUFFER PaintBuffer = ::BeginBufferedPaint(
            WindowDeviceContext,
            &ClientRect,
            BPBF_TOPDOWNDIB,
            &PaintParameters,
            &DeviceContext);
        if (!PaintBuffer)
        {
            return;
        }

        bool HighContrast = ::IsHighContrast();
        bool Dark = GetRValue(ListView_GetTextColor(
            Context.ListWindowHandle)) > 0x7F;

        COLORREF TextColor = Dark ? RGB(0xC8, 0xC8, 0xC8) : RGB(0x5A, 0x5A, 0x5A);
        BYTE DividerColor = Dark ? 0x46 : 0xD0;
        if (HighContrast)
        {
            TextColor = ::GetSysColor(COLOR_WINDOWTEXT);
            ::FillRect(
                DeviceContext,
                &ClientRect,
                ::GetSysColorBrush(COLOR_WINDOW));
            ::BufferedPaintSetAlpha(PaintBuffer, &ClientRect, 255);
        }

        HTHEME ThemeHandle = ::OpenThemeData(
            hWnd,
            L"CompositedWindow::Window");
        HGDIOBJ PreviousFont = ::SelectObject(
            DeviceContext,
            Context.FontHandle);

        RECT TextRect = ClientRect;
        TextRect.left = Scale(16);
        TextRect.right -= Scale(16);
        for (std::wstring const& Part : Context.Parts)
        {
            if (Part.empty() || TextRect.left >= TextRect.right)
            {
                continue;
            }

            if (TextRect.left > Scale(16))
            {
                RECT Divider = TextRect;
                Divider.left += Scale(12);
                Divider.right = Divider.left + 1;
                Divider.top += Scale(9);
                Divider.bottom -= Scale(9);
                HBRUSH DividerBrush = ::CreateSolidBrush(
                    HighContrast
                    ? TextColor
                    : RGB(DividerColor, DividerColor, DividerColor));
                ::FillRect(DeviceContext, &Divider, DividerBrush);
                ::DeleteObject(DividerBrush);
                ::BufferedPaintSetAlpha(PaintBuffer, &Divider, 255);
                TextRect.left = Divider.right + Scale(12);
            }

            DTTOPTS TextOptions = {};
            TextOptions.dwSize = sizeof(DTTOPTS);
            TextOptions.dwFlags = DTT_COMPOSITED | DTT_TEXTCOLOR;
            TextOptions.crText = TextColor;
            ::DrawThemeTextEx(
                ThemeHandle,
                DeviceContext,
                0,
                0,
                Part.c_str(),
                static_cast<int>(Part.size()),
                DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX | DT_END_ELLIPSIS,
                &TextRect,
                &TextOptions);

            SIZE TextSize = {};
            ::GetTextExtentPoint32W(
                DeviceContext,
                Part.c_str(),
                static_cast<int>(Part.size()),
                &TextSize);
            TextRect.left += TextSize.cx;
        }

        ::SelectObject(DeviceContext, PreviousFont);
        if (ThemeHandle)
        {
            ::CloseThemeData(ThemeHandle);
        }
        ::EndBufferedPaint(PaintBuffer, TRUE);
    }

    static LRESULT CALLBACK WindowProcedure(
        _In_ HWND hWnd,
        _In_ UINT uMsg,
        _In_ WPARAM wParam,
        _In_ LPARAM lParam)
    {
        StatusBar* Context = reinterpret_cast<StatusBar*>(
            ::GetWindowLongPtrW(hWnd, GWLP_USERDATA));

        switch (uMsg)
        {
        case WM_NCCREATE:
        {
            Context = new StatusBar();
            Context->ListWindowHandle = reinterpret_cast<HWND>(
                reinterpret_cast<LPCREATESTRUCTW>(lParam)->lpCreateParams);
            ::SetWindowLongPtrW(
                hWnd,
                GWLP_USERDATA,
                reinterpret_cast<LONG_PTR>(Context));
            ::BufferedPaintInit();
            break;
        }
        case WM_NCDESTROY:
        {
            ::BufferedPaintUnInit();
            ::SetWindowLongPtrW(hWnd, GWLP_USERDATA, 0);
            if (Context)
            {
                if (Context->FontHandle)
                {
                    ::DeleteObject(Context->FontHandle);
                }
                delete Context;
            }
            break;
        }
        case WM_ERASEBKGND:
            return TRUE;
        case WM_PAINT:
        {
            PAINTSTRUCT PaintStruct = {};
            HDC DeviceContext = ::BeginPaint(hWnd, &PaintStruct);
            if (DeviceContext && Context)
            {
                ::Paint(hWnd, DeviceContext, *Context);
            }
            ::EndPaint(hWnd, &PaintStruct);
            return 0;
        }
        case WM_SIZE:
        case WM_THEMECHANGED:
            ::InvalidateRect(hWnd, nullptr, FALSE);
            break;
        case WM_SETTINGCHANGE:
            if (Context)
            {
                Context->FontDpi = 0;
            }
            ::InvalidateRect(hWnd, nullptr, FALSE);
            break;
        default:
            break;
        }

        return ::DefWindowProcW(hWnd, uMsg, wParam, lParam);
    }
}

HWND LalaZip::CreateStatusBar(
    _In_ HWND ParentWindowHandle,
    _In_ HWND ListWindowHandle)
{
    static ATOM ClassAtom = ([]() -> ATOM
    {
        WNDCLASSEXW WindowClass = {};
        WindowClass.cbSize = sizeof(WNDCLASSEXW);
        WindowClass.lpfnWndProc = ::WindowProcedure;
        WindowClass.hInstance = ::GetModuleHandleW(nullptr);
        WindowClass.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
        WindowClass.lpszClassName = g_ClassName;
        return ::RegisterClassExW(&WindowClass);
    }());
    if (!ClassAtom)
    {
        return nullptr;
    }

    return ::CreateWindowExW(
        0,
        g_ClassName,
        nullptr,
        WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS,
        0,
        0,
        0,
        0,
        ParentWindowHandle,
        nullptr,
        ::GetModuleHandleW(nullptr),
        ListWindowHandle);
}

void LalaZip::UpdateStatusBar(
    _In_ HWND WindowHandle,
    _In_ std::vector<std::wstring> const& Parts)
{
    StatusBar* Context = WindowHandle ? reinterpret_cast<StatusBar*>(
        ::GetWindowLongPtrW(WindowHandle, GWLP_USERDATA)) : nullptr;
    if (!Context || Context->Parts == Parts)
    {
        return;
    }
    Context->Parts = Parts;

    // The window text is what the screen readers read.
    std::wstring Text;
    for (std::wstring const& Part : Parts)
    {
        if (!Part.empty())
        {
            Text += Text.empty() ? L"" : L", ";
            Text += Part;
        }
    }
    ::SetWindowTextW(WindowHandle, Text.c_str());
    ::InvalidateRect(WindowHandle, nullptr, FALSE);
}
