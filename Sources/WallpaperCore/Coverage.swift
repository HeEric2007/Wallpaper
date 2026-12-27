import CoreGraphics

public enum Coverage {
    /// Whether `windows` together hide practically all of `area`. Sampling a grid is cheap and
    /// forgives the small gaps left by rounded corners and tiled windows.
    public static func isCovered(_ area: CGRect, by windows: [CGRect]) -> Bool {
        let (columns, rows) = (32, 20)
        var exposed = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let point = CGPoint(x: area.minX + area.width * (Double(column) + 0.5) / Double(columns),
                                    y: area.minY + area.height * (Double(row) + 0.5) / Double(rows))
                if !windows.contains(where: { $0.contains(point) }) {
                    exposed += 1
                    if exposed * 50 > columns * rows { return false } // more than 2% showing
                }
            }
        }
        return true
    }
}
