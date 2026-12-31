import UIKit

/// Stands in for the form while the page loads, at roughly its first height.
final class SkeletonView: UIView {
    static let height: CGFloat = 220

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        let rows: [CGFloat] = [53, 53, 53, 44]
        var previous: NSLayoutYAxisAnchor = topAnchor
        for (index, rowHeight) in rows.enumerated() {
            let row = UIView()
            row.backgroundColor = .tertiarySystemFill
            row.layer.cornerRadius = 8
            row.translatesAutoresizingMaskIntoConstraints = false
            addSubview(row)
            NSLayoutConstraint.activate([
                row.topAnchor.constraint(equalTo: previous, constant: index == 0 ? 8 : 10),
                row.leadingAnchor.constraint(equalTo: leadingAnchor),
                row.trailingAnchor.constraint(equalTo: trailingAnchor),
                row.heightAnchor.constraint(equalToConstant: rowHeight),
            ])
            previous = row.bottomAnchor
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
