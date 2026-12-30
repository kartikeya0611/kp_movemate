import UIKit

/// The condensed system font in navigation and tab bars, which `fontWidth` doesn't reach.
///
/// Only the fonts are set, so the bars keep the system's backgrounds. The navigation bar takes its own text
/// attributes: a `UINavigationBarAppearance` would replace its background.
enum CondensedBars {
    @MainActor
    static func install() {
        let title = font(size: 17, weight: .semibold, style: .headline, maximum: 23)
        let largeTitle = font(size: 34, weight: .bold, style: .largeTitle, maximum: 52)
        UINavigationBar.appearance().titleTextAttributes = [.font: title]
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: largeTitle]

        let button = font(size: 17, weight: .medium, style: .body, maximum: 23)
        for state: UIControl.State in [.normal, .highlighted, .disabled, .focused] {
            UIBarButtonItem.appearance().setTitleTextAttributes([.font: button], for: state)
        }

        // The muscle map's segmented control.
        let segment = font(size: 15, weight: .semibold, style: .subheadline, maximum: 21)
        for state: UIControl.State in [.normal, .selected] {
            UISegmentedControl.appearance().setTitleTextAttributes([.font: segment], for: state)
        }

        // Tab bars hardly grow with the text size. The iOS 27 tab bar ignores `UITabBarItem`'s own attributes, so this
        // one takes an appearance, left at the default apart from the fonts.
        let tab = font(size: 10, weight: .medium, style: .caption2, maximum: 12)
        let tabBar = UITabBarAppearance()
        for layout in [tabBar.stackedLayoutAppearance, tabBar.inlineLayoutAppearance, tabBar.compactInlineLayoutAppearance] {
            layout.normal.titleTextAttributes = [.font: tab]
            layout.selected.titleTextAttributes = [.font: tab]
        }
        UITabBar.appearance().standardAppearance = tabBar
    }

    /// `size` is the one at the standard text size.
    @MainActor
    private static func font(
        size: CGFloat, weight: UIFont.Weight, style: UIFont.TextStyle, maximum: CGFloat
    ) -> UIFont {
        UIFontMetrics(forTextStyle: style).scaledFont(
            for: .systemFont(ofSize: size, weight: weight, width: .condensed), maximumPointSize: maximum)
    }
}
