/*
 * PROJECT:    LalaZip
 * FILE:       LalaZip.StatusBar.h
 * PURPOSE:    Definition for the status bar of the file manager
 *
 * LICENSE:    The MIT License
 */

#ifndef LALAZIP_STATUS_BAR
#define LALAZIP_STATUS_BAR

#include <Windows.h>

#include <string>
#include <vector>

namespace LalaZip
{
    // The color of the text of the list is used to follow the display theme.
    HWND CreateStatusBar(
        _In_ HWND ParentWindowHandle,
        _In_ HWND ListWindowHandle);

    // Empty parts are not shown.
    void UpdateStatusBar(
        _In_ HWND WindowHandle,
        _In_ std::vector<std::wstring> const& Parts);
}

#endif // !LALAZIP_STATUS_BAR
