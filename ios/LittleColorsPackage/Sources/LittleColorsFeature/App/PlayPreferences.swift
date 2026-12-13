import Foundation

struct PlayPreferences: Codable, Equatable {
    var sounds = true
    var music = true
    var darkMode = false
    var autoSaveGallery = true
    var mode = DrawingMode.assisted
    var page = 0
    var learningSelected = false
    var learningBook = LearningBook.abc
    var learningAbcLesson = 0
    var learningNumbersLesson = 0
    var learningFollow = false

    static let key = "littlecolors.play.v1"

    static func load(defaults: UserDefaults = .standard) throws -> Self {
        guard let data = defaults.data(forKey: key) else { return Self() }
        let value = try JSONDecoder().decode(Self.self, from: data)
        guard (0..<100).contains(value.page), (0..<26).contains(value.learningAbcLesson),
              (0..<10).contains(value.learningNumbersLesson) else {
            throw LittleColorsError.resource("The saved lesson or picture selection is invalid")
        }
        return value
    }

    func save(defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: Self.key)
    }

    var lessonIndex: Int {
        get { learningBook == .abc ? learningAbcLesson : learningNumbersLesson }
        set {
            if learningBook == .abc { learningAbcLesson = newValue }
            else { learningNumbersLesson = newValue }
        }
    }
}

struct LessonCountState: Equatable {
    private(set) var assigned: [Int]
    private(set) var counted = 0

    init(total: Int) { assigned = Array(repeating: 0, count: total) }

    mutating func tap(_ slot: Int) -> Int {
        precondition(assigned.indices.contains(slot))
        if counted == assigned.count {
            assigned = Array(repeating: 0, count: assigned.count)
            counted = 0
        }
        if assigned[slot] == 0 {
            counted += 1
            assigned[slot] = counted
        }
        return assigned[slot]
    }
}

struct HoldTiming {
    private(set) var started: TimeInterval?
    mutating func begin(at time: TimeInterval) { started = time }
    mutating func cancel() { started = nil }
    func fraction(at time: TimeInterval, duration: TimeInterval) -> Double {
        guard let started else { return 0 }
        return min(1, max(0, (time - started) / duration))
    }
    mutating func complete(at time: TimeInterval, duration: TimeInterval) -> Bool {
        guard started != nil, fraction(at: time, duration: duration) >= 1 else { return false }
        cancel()
        return true
    }
}
