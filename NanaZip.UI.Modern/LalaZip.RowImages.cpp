/*
 * PROJECT:    LalaZip
 * FILE:       LalaZip.RowImages.cpp
 * PURPOSE:    Implementation for the file icons of the details view
 *
 * LICENSE:    The MIT License
 */

#include "LalaZip.RowImages.h"

#include <algorithm>
#include <utility>

LalaZip::RowImages::RowImages(
    _In_ HIMAGELIST SystemImages,
    _In_ int RowHeight,
    _In_ int Space) :
    m_SystemImages(SystemImages)
{
    int IconWidth = 0;
    int IconHeight = 0;
    if (!::ImageList_GetIconSize(SystemImages, &IconWidth, &IconHeight) ||
        RowHeight <= IconHeight)
    {
        return;
    }
    this->m_Width = IconWidth + Space;
    this->m_Height = RowHeight;
    this->m_IconLeft = Space / 3;
    this->m_Handle = ::ImageList_Create(
        this->m_Width,
        this->m_Height,
        ILC_COLOR32,
        16,
        16);
}

LalaZip::RowImages::~RowImages()
{
    if (this->m_Handle)
    {
        ::ImageList_Destroy(this->m_Handle);
    }
}

void LalaZip::RowImages::Swap(
    _Inout_ RowImages& Other)
{
    std::swap(this->m_SystemImages, Other.m_SystemImages);
    std::swap(this->m_Handle, Other.m_Handle);
    std::swap(this->m_Width, Other.m_Width);
    std::swap(this->m_Height, Other.m_Height);
    std::swap(this->m_IconLeft, Other.m_IconLeft);
    std::swap(this->m_Indexes, Other.m_Indexes);
    std::swap(this->m_SystemIndexes, Other.m_SystemIndexes);
}

int LalaZip::RowImages::FromSystem(
    _In_ int SystemIndex)
{
    if (!this->m_Handle)
    {
        return SystemIndex;
    }

    auto Iterator = this->m_Indexes.find(SystemIndex);
    if (Iterator != this->m_Indexes.end())
    {
        return Iterator->second;
    }

    int Index = this->Copy(SystemIndex);
    if (Index < 0)
    {
        return I_IMAGENONE;
    }
    this->m_Indexes.emplace(SystemIndex, Index);
    this->m_SystemIndexes.push_back(SystemIndex);
    return Index;
}

int LalaZip::RowImages::ToSystem(
    _In_ int Index) const
{
    if (!this->m_Handle)
    {
        return Index;
    }
    return Index >= 0 && Index < static_cast<int>(this->m_SystemIndexes.size())
        ? this->m_SystemIndexes[Index]
        : 0;
}

int LalaZip::RowImages::Copy(
    _In_ int SystemIndex)
{
    HICON IconHandle = ::ImageList_GetIcon(
        this->m_SystemImages,
        SystemIndex,
        ILD_TRANSPARENT);
    if (!IconHandle)
    {
        return -1;
    }

    int Result = -1;
    ICONINFO IconInformation = {};
    if (::GetIconInfo(IconHandle, &IconInformation))
    {
        HDC DeviceContext = ::CreateCompatibleDC(nullptr);

        BITMAPINFO BitmapInformation = {};
        BITMAPINFOHEADER& Header = BitmapInformation.bmiHeader;
        Header.biSize = sizeof(BITMAPINFOHEADER);
        Header.biWidth = this->m_Width;
        Header.biHeight = -this->m_Height;
        Header.biPlanes = 1;
        Header.biBitCount = 32;
        Header.biCompression = BI_RGB;
        UINT32* Bits = nullptr;
        HBITMAP BitmapHandle = ::CreateDIBSection(
            DeviceContext,
            &BitmapInformation,
            DIB_RGB_COLORS,
            reinterpret_cast<void**>(&Bits),
            nullptr,
            0);

        BITMAP Icon = {};
        if (BitmapHandle &&
            IconInformation.hbmColor &&
            ::GetObjectW(IconInformation.hbmColor, sizeof(BITMAP), &Icon) &&
            this->m_IconLeft + Icon.bmWidth <= this->m_Width &&
            Icon.bmHeight <= this->m_Height)
        {
            std::size_t Count =
                static_cast<std::size_t>(Icon.bmWidth) * Icon.bmHeight;
            std::vector<UINT32> Pixels(Count);
            Header.biWidth = Icon.bmWidth;
            Header.biHeight = -Icon.bmHeight;
            ::GetDIBits(
                DeviceContext,
                IconInformation.hbmColor,
                0,
                Icon.bmHeight,
                Pixels.data(),
                &BitmapInformation,
                DIB_RGB_COLORS);

            bool HasAlpha = false;
            for (std::size_t i = 0; i < Count && !HasAlpha; ++i)
            {
                HasAlpha = (Pixels[i] >> 24) != 0;
            }
            if (!HasAlpha)
            {
                // An old icon, which has a mask for its transparent pixels.
                std::vector<UINT32> Mask(Count);
                ::GetDIBits(
                    DeviceContext,
                    IconInformation.hbmMask,
                    0,
                    Icon.bmHeight,
                    Mask.data(),
                    &BitmapInformation,
                    DIB_RGB_COLORS);
                for (std::size_t i = 0; i < Count; ++i)
                {
                    Pixels[i] = (Mask[i] & 0xFFFFFF)
                        ? 0
                        : (Pixels[i] | 0xFF000000);
                }
            }

            int IconTop = (this->m_Height - Icon.bmHeight) / 2;
            for (int y = 0; y < Icon.bmHeight; ++y)
            {
                std::copy_n(
                    Pixels.data() + y * Icon.bmWidth,
                    Icon.bmWidth,
                    Bits + (IconTop + y) * this->m_Width + this->m_IconLeft);
            }

            Result = ::ImageList_Add(this->m_Handle, BitmapHandle, nullptr);
        }

        if (BitmapHandle)
        {
            ::DeleteObject(BitmapHandle);
        }
        ::DeleteDC(DeviceContext);
        if (IconInformation.hbmColor)
        {
            ::DeleteObject(IconInformation.hbmColor);
        }
        ::DeleteObject(IconInformation.hbmMask);
    }
    ::DestroyIcon(IconHandle);
    return Result;
}
