import Foundation

extension Double {
    var percentString: String {
        Self.percentFormatter.string(from: NSNumber(value: self)) ?? "\(Int(self * 100))%"
    }

    private static let percentFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.maximumFractionDigits = 0
        return formatter
    }()
}
