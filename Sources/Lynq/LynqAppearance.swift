import Foundation

/// Visual settings for the checkout form. Every field is optional; an unset
/// field keeps the theme's own value. Colours are hex (`#2563eb` or `#26e`).
///
/// An invalid entry never blocks checkout: it is ignored and the theme's own
/// value applies. With a `pk_test_…` key the SDK prints why.
public struct LynqAppearance: Sendable, Equatable {
    public enum Theme: String, Sendable { case light, dark }
    public enum Labels: String, Sendable { case above, floating }

    /// Base palette. Defaults to `.light`.
    public var theme: Theme?
    /// `.above` (default) keeps labels above each field; `.floating` shows them
    /// inside the field and moves them up as the customer types.
    public var labels: Labels?
    /// Pay button, focus rings and the selected payment method.
    public var colorPrimary: String?
    /// Background of the fields and payment-method list.
    public var colorBackground: String?
    /// Text and labels.
    public var colorText: String?
    /// Borders between and around fields.
    public var colorBorder: String?
    /// Error text and invalid fields.
    public var colorDanger: String?
    /// Corner radius of fields, the method list and the pay button, `"0px"`–`"99px"`.
    public var borderRadius: String?

    public init(
        theme: Theme? = nil,
        labels: Labels? = nil,
        colorPrimary: String? = nil,
        colorBackground: String? = nil,
        colorText: String? = nil,
        colorBorder: String? = nil,
        colorDanger: String? = nil,
        borderRadius: String? = nil
    ) {
        self.theme = theme
        self.labels = labels
        self.colorPrimary = colorPrimary
        self.colorBackground = colorBackground
        self.colorText = colorText
        self.colorBorder = colorBorder
        self.colorDanger = colorDanger
        self.borderRadius = borderRadius
    }

    /// The entries that pass validation, plus a warning for each one dropped.
    func validated() -> (items: [URLQueryItem], warnings: [String]) {
        var items: [URLQueryItem] = []
        var warnings: [String] = []
        if let theme { items.append(URLQueryItem(name: "theme", value: theme.rawValue)) }
        if let labels { items.append(URLQueryItem(name: "labels", value: labels.rawValue)) }
        let colors: [(String, String?)] = [
            ("colorPrimary", colorPrimary), ("colorBackground", colorBackground),
            ("colorText", colorText), ("colorBorder", colorBorder), ("colorDanger", colorDanger),
        ]
        for case let (name, value?) in colors {
            if value.wholeMatch(of: #/#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})/#) != nil {
                items.append(URLQueryItem(name: name, value: value))
            } else {
                warnings.append("appearance.\(name) must be a hex colour such as #2563eb and was ignored.")
            }
        }
        if let borderRadius {
            if borderRadius.wholeMatch(of: #/\d{1,2}px/#) != nil {
                items.append(URLQueryItem(name: "borderRadius", value: borderRadius))
            } else {
                warnings.append("appearance.borderRadius must be whole pixels from '0px' to '99px' and was ignored.")
            }
        }
        return (items, warnings)
    }

    var fragmentItems: [URLQueryItem] { validated().items }
}
