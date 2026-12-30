import Foundation

/// Local-day totals only. The set of held keys is never written to disk.
final class KeyHistory {
    private let directory = URL.applicationSupportDirectory.appending(path: "Air75 Codex Light/Heatmaps")
    private(set) var today = Calendar.current.startOfDay(for: Date())
    private(set) var pressed: Set<Int> = []
    private(set) var counts: [Int: Int] = [:]
    private var dirty = false
    private(set) var saveFailed = false
    var changed: () -> Void = {}
    var background = UserDefaults.standard.object(forKey: "backgroundCounting") as? Bool ?? true {
        didSet { UserDefaults.standard.set(background, forKey: "backgroundCounting") }
    }

    init() {
        counts = load(file(today))
    }

    private func filename(_ day: Date) -> String {
        let date = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d.json", date.year!, date.month!, date.day!)
    }

    private func file(_ day: Date) -> URL {
        directory.appending(path: filename(day))
    }

    private func load(_ url: URL) -> [Int: Int] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([Int: Int].self, from: data)) ?? [:]
    }

    // Today's file can lag behind the live counters. Only read closed days here.
    func pastCounts(in interval: DateInterval?) -> [Int: Int] {
        if let interval {
            guard interval.start < today else { return [:] }
            if Calendar.current.date(byAdding: .day, value: 1, to: interval.start) == interval.end {
                return load(file(interval.start))
            }
        }
        let start = interval.map { filename($0.start) } ?? ""
        let end = filename(min(interval?.end ?? today, today))
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var result = [Int: Int]()
        for url in files {
            let name = url.lastPathComponent
            guard name >= start, name < end,
                  name.wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2}\.json/#) != nil else { continue }
            result.merge(load(url), uniquingKeysWith: +)
        }
        return result
    }

    func flush() {
        guard dirty else { return }
        guard (try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)) != nil,
              let data = try? JSONEncoder().encode(counts),
              (try? data.write(to: file(today), options: .atomic)) != nil else {
            saveFailed = true
            return
        }
        dirty = false
        saveFailed = false
    }

    func checkDate() {
        let day = Calendar.current.startOfDay(for: Date())
        guard day != today else { return }
        flush()
        today = day
        counts = load(file(day))
        changed()
    }

    func receive(_ usage: Int, down: Bool) {
        guard KeyboardView.usages.contains(usage) else { return }
        if down {
            guard pressed.insert(usage).inserted else { return }
            checkDate()
            counts[usage, default: 0] += 1
            dirty = true
        } else {
            guard pressed.remove(usage) != nil else { return }
        }
        changed()
    }

    func releaseKeys() {
        guard !pressed.isEmpty else { return }
        pressed.removeAll()
        changed()
    }

    func clear(_ day: Date) -> Bool {
        if day == today {
            counts.removeAll()
            dirty = true
            flush()
            changed()
            return !saveFailed
        }
        return (try? FileManager.default.removeItem(at: file(day))) != nil
    }
}
