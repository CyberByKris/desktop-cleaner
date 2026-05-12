import Foundation

final class PathBuilder {
    func destinationDirectory(root: URL, category: CategoryType, date: Date) -> URL {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: date)
        let monthIndex = calendar.component(.month, from: date)
        let monthName = monthName(for: monthIndex)
        let monthFolder = "\(monthIndex) - \(monthName)"

        return root
            .appendingPathComponent(category.folderName, isDirectory: true)
            .appendingPathComponent(String(year), isDirectory: true)
            .appendingPathComponent(monthFolder, isDirectory: true)
    }

    private func monthName(for month: Int) -> String {
        let idx = min(max(month, 1), 12) - 1
        return DateFormatter.monthNames[idx]
    }
}
