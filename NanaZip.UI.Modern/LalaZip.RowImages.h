/*
 * PROJECT:    LalaZip
 * FILE:       LalaZip.RowImages.h
 * PURPOSE:    Definition for the file icons of the details view
 *
 * LICENSE:    The MIT License
 */

#ifndef LALAZIP_ROWIMAGES
#define LALAZIP_ROWIMAGES

#include <Windows.h>
#include <CommCtrl.h>

#include <unordered_map>
#include <vector>

namespace LalaZip
{
    // The rows of a details view are as high as its images, and an image is
    // drawn over the whole height. So higher rows need images which have the
    // space around the icon. Every kind of icon is copied once from the system
    // image list, at its first use.
    class RowImages
    {
    public:

        RowImages() = default;

        // The space is what is added to the width of the icons, mostly between
        // the icon and the name.
        RowImages(
            _In_ HIMAGELIST SystemImages,
            _In_ int RowHeight,
            _In_ int Space);

        ~RowImages();

        RowImages(RowImages const&) = delete;
        RowImages& operator=(RowImages const&) = delete;

        void Swap(
            _Inout_ RowImages& Other);

        // Null if the images of the system are used as they are.
        HIMAGELIST Handle() const
        {
            return this->m_Handle;
        }

        int FromSystem(
            _In_ int SystemIndex);

        int ToSystem(
            _In_ int Index) const;

    private:

        int Copy(
            _In_ int SystemIndex);

        HIMAGELIST m_SystemImages = nullptr;
        HIMAGELIST m_Handle = nullptr;
        int m_Width = 0;
        int m_Height = 0;
        int m_IconLeft = 0;
        std::unordered_map<int, int> m_Indexes;
        std::vector<int> m_SystemIndexes;
    };
}

#endif // !LALAZIP_ROWIMAGES
