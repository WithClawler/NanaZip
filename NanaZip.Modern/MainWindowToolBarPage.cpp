#include "pch.h"
#include "MainWindowToolBarPage.h"
#if __has_include("MainWindowToolBarPage.g.cpp")
#include "MainWindowToolBarPage.g.cpp"
#endif

#include <winrt/Windows.UI.Xaml.Automation.h>
#include <winrt/Windows.UI.Xaml.Media.h>

#include "NanaZip.Modern.h"

#include <Mile.Helpers.CppWinRT.h>

namespace winrt
{
    using Windows::Foundation::Point;
    using Windows::UI::Xaml::FrameworkElement;
    using Windows::UI::Xaml::ThicknessHelper;
    using Windows::UI::Xaml::Visibility;
    using Windows::UI::Xaml::Automation::AutomationProperties;
    using Windows::UI::Xaml::Controls::Button;
    using Windows::UI::Xaml::Controls::Control;
    using Windows::UI::Xaml::Controls::TextBlock;
    using Windows::UI::Xaml::Controls::ToolTipService;
}

namespace
{
    namespace ToolBarCommandID
    {
        enum
        {
            Extract = 1071,
            Add = 1070,
            Test = 1072,
            Copy = 546,
            Move = 547,
            Delete = 548,
            Options = 900,
        };
    }

    namespace MenuIndex
    {
        enum
        {
            File = 0,
            Edit,
            View,
            Bookmarks,
            Count
        };
    }

    // The menu captions have an ellipsis which the buttons do not need.
    static winrt::hstring GetButtonLabel(
        _In_ UINT32 ResourceId)
    {
        LPCWSTR Resource = ::K7ModernGetLegacyStringResource(ResourceId);
        std::wstring Label = Resource ? Resource : L"";
        while (!Label.empty() &&
            (Label.back() == L'.' || Label.back() == L'\x2026'))
        {
            Label.pop_back();
        }
        return winrt::hstring(Label);
    }
}

namespace winrt::NanaZip::Modern::implementation
{
    MainWindowToolBarPage::MainWindowToolBarPage(
        _In_ HWND WindowHandle,
        _In_ HMENU MoreMenu) :
        m_WindowHandle(WindowHandle),
        m_MoreMenu(MoreMenu)
    {

    }

    void MainWindowToolBarPage::InitializeComponent()
    {
        MainWindowToolBarPageT::InitializeComponent();

        struct
        {
            winrt::Button Button;
            winrt::TextBlock Label;
            winrt::hstring Text;
        } const Items[] =
        {
            { this->ExtractButton(), this->ExtractLabel(), ::GetButtonLabel(7201) },
            { this->AddButton(), this->AddLabel(), ::GetButtonLabel(7200) },
            { this->TestButton(), this->TestLabel(), ::GetButtonLabel(7202) },
            { this->CopyButton(), this->CopyLabel(), ::GetButtonLabel(7203) },
            { this->MoveButton(), this->MoveLabel(), ::GetButtonLabel(7204) },
            { this->DeleteButton(), this->DeleteLabel(), ::GetButtonLabel(7205) },
            { this->OptionsButton(), this->OptionsLabel(), ::GetButtonLabel(900) },
            {
                this->MoreButton(),
                this->MoreLabel(),
                Mile::WinRT::GetLocalizedString(
                    L"NanaZip.Modern/MainWindowToolBarPage/MoreButtonText",
                    L"More")
            },
        };

        for (auto const& Item : Items)
        {
            Item.Label.Text(Item.Text);
            winrt::AutomationProperties::SetName(Item.Button, Item.Text);
        }
    }

    void MainWindowToolBarPage::SetLabelsVisible(
        _In_ bool Visible)
    {
        if (Visible == this->m_LabelsVisible)
        {
            return;
        }
        this->m_LabelsVisible = Visible;

        winrt::TextBlock const Labels[] =
        {
            this->ExtractLabel(),
            this->AddLabel(),
            this->TestLabel(),
            this->CopyLabel(),
            this->MoveLabel(),
            this->DeleteLabel(),
            this->OptionsLabel(),
            this->MoreLabel(),
        };
        winrt::Button const Buttons[] =
        {
            this->ExtractButton(),
            this->AddButton(),
            this->TestButton(),
            this->CopyButton(),
            this->MoveButton(),
            this->DeleteButton(),
            this->OptionsButton(),
            this->MoreButton(),
        };

        for (std::size_t i = 0; i < std::size(Labels); ++i)
        {
            Labels[i].Visibility(
                Visible ? winrt::Visibility::Visible
                        : winrt::Visibility::Collapsed);
            winrt::ToolTipService::SetToolTip(
                Buttons[i],
                Visible ? nullptr : winrt::box_value(Labels[i].Text()));

            // Without the labels, the buttons only need the space for the icons.
            if (Visible)
            {
                Buttons[i].ClearValue(winrt::FrameworkElement::MinWidthProperty());
                Buttons[i].ClearValue(winrt::Control::PaddingProperty());
            }
            else
            {
                Buttons[i].MinWidth(36);
                Buttons[i].Padding(winrt::ThicknessHelper::FromUniformLength(0));
            }
        }
    }

    void MainWindowToolBarPage::PageSizeChanged(
        winrt::IInspectable const& sender,
        winrt::SizeChangedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);

        if (this->m_LabelsVisible)
        {
            this->m_LabeledWidth =
                this->MainCommands().DesiredSize().Width +
                this->OtherCommands().DesiredSize().Width +
                16; // The horizontal padding of the page.
        }

        this->SetLabelsVisible(e.NewSize().Width >= this->m_LabeledWidth);
    }

    void MainWindowToolBarPage::PostCommand(
        _In_ UINT CommandId)
    {
        ::PostMessageW(
            this->m_WindowHandle,
            WM_COMMAND,
            MAKEWPARAM(CommandId, BN_CLICKED),
            0);
    }

    void MainWindowToolBarPage::ExtractButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);
        UNREFERENCED_PARAMETER(e);

        this->PostCommand(ToolBarCommandID::Extract);
    }

    void MainWindowToolBarPage::AddButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);
        UNREFERENCED_PARAMETER(e);

        this->PostCommand(ToolBarCommandID::Add);
    }

    void MainWindowToolBarPage::TestButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);
        UNREFERENCED_PARAMETER(e);

        this->PostCommand(ToolBarCommandID::Test);
    }

    void MainWindowToolBarPage::CopyButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);
        UNREFERENCED_PARAMETER(e);

        this->PostCommand(ToolBarCommandID::Copy);
    }

    void MainWindowToolBarPage::MoveButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);
        UNREFERENCED_PARAMETER(e);

        this->PostCommand(ToolBarCommandID::Move);
    }

    void MainWindowToolBarPage::DeleteButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);
        UNREFERENCED_PARAMETER(e);

        this->PostCommand(ToolBarCommandID::Delete);
    }

    void MainWindowToolBarPage::OptionsButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(sender);
        UNREFERENCED_PARAMETER(e);

        this->PostCommand(ToolBarCommandID::Options);
    }

    void MainWindowToolBarPage::MoreButtonClick(
        winrt::IInspectable const& sender,
        winrt::RoutedEventArgs const& e)
    {
        UNREFERENCED_PARAMETER(e);

        winrt::Button Button = sender.as<winrt::Button>();
        winrt::Point LogicalPoint = Button.TransformToVisual(
            this->Content()).TransformPoint(winrt::Point(
                static_cast<float>(Button.ActualWidth()),
                static_cast<float>(Button.ActualHeight())));

        UINT DpiValue = ::GetDpiForWindow(this->m_WindowHandle);

        POINT MenuPosition = {};
        MenuPosition.x = ::MulDiv(
            static_cast<int>(LogicalPoint.X),
            DpiValue,
            USER_DEFAULT_SCREEN_DPI);
        MenuPosition.y = ::MulDiv(
            static_cast<int>(LogicalPoint.Y),
            DpiValue,
            USER_DEFAULT_SCREEN_DPI);
        ::MapWindowPoints(
            this->m_WindowHandle,
            HWND_DESKTOP,
            &MenuPosition,
            1);

        for (int i = MenuIndex::File; i < MenuIndex::Count; ++i)
        {
            ::SendMessageW(
                this->m_WindowHandle,
                WM_INITMENUPOPUP,
                reinterpret_cast<WPARAM>(::GetSubMenu(this->m_MoreMenu, i)),
                i);
        }

        WPARAM Command = ::TrackPopupMenuEx(
            this->m_MoreMenu,
            TPM_RIGHTALIGN | TPM_NONOTIFY | TPM_RETURNCMD,
            MenuPosition.x,
            MenuPosition.y,
            this->m_WindowHandle,
            nullptr);
        if (Command)
        {
            ::PostMessageW(this->m_WindowHandle, WM_COMMAND, Command, 0);
        }
    }
}

EXTERN_C LPVOID WINAPI K7ModernCreateMainWindowToolBarPage(
    _In_ HWND ParentWindowHandle,
    _In_ HMENU MoreMenuHandle)
{
    using Interface =
        winrt::NanaZip::Modern::MainWindowToolBarPage;
    using Implementation =
        winrt::NanaZip::Modern::implementation::MainWindowToolBarPage;

    Interface Window = winrt::make<Implementation>(
        ParentWindowHandle,
        MoreMenuHandle);
    return winrt::detach_abi(Window);
}
