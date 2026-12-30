import Foundation
import Testing
@testable import BoldShiftCore

struct KeptPlaceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func reread(_ place: KeptPlace, after seconds: TimeInterval = 0) throws -> KeptPlace {
        KeptPlace.read(try JSONEncoder().encode(place), now: now + seconds)
    }

    @Test func setupComesBackForAWeek() throws {
        var place = KeptPlace()
        place.startSetup(.init(goal: .interview, start: .event, now: now))
        place.updateSetup(now: now) { $0.day = .on(20_900); $0.line = "Good morning, I'm Sam." }
        let kept = try #require(try reread(place, after: 6 * 86_400).setup)
        #expect(kept.goal == .interview && kept.start == .event)
        #expect(kept.day == .on(20_900) && kept.line == "Good morning, I'm Sam.")
        #expect(try reread(place, after: 7 * 86_400).setup == nil)
        // A clock moved back can't keep it for ever.
        #expect(try reread(place, after: -60).setup == nil)
    }

    @Test func aFinishedSetupTakesNoMoreAnswers() {
        var place = KeptPlace()
        place.startSetup(.init(goal: .call, now: now))
        place.startSetup(nil)
        place.updateSetup { $0.choice = 1 }
        #expect(place == KeptPlace())
    }

    @Test func wordsStayUntilSavedOrDiscarded() throws {
        var place = KeptPlace()
        place.keep("I asked", for: .note(.social, 12), saved: "")
        place.keep("I spoke up", for: .moment)
        // Older than any page or setup: words don't run out.
        var kept = try reread(place, after: 400 * 86_400)
        #expect(kept.words(for: .note(.social, 12)) == "I asked")
        #expect(kept.words(for: .note(.speaking, 12)) == nil)
        kept.forget(.note(.social, 12))
        #expect(kept.words(for: .note(.social, 12)) == nil && kept.words(for: .moment) == "I spoke up")
    }

    @Test func wordsThatMatchTheSavedNoteNeedNoCopy() {
        var place = KeptPlace()
        place.keep("Changed", for: .note(.social, 1), saved: "Saved")
        place.keep("Saved", for: .note(.social, 1), saved: "Saved")
        #expect(place == KeptPlace())
        // Clearing a saved note is a change too.
        place.keep("", for: .note(.social, 1), saved: "Saved")
        #expect(place.words(for: .note(.social, 1)) == "")
    }

    @Test func onlyTheNewestWordsAreKept() throws {
        var place = KeptPlace()
        for id in 1...20 { place.keep("Note \(id)", for: .note(.social, id)) }
        #expect(place.words(for: .note(.social, 8)) == nil)
        #expect(place.words(for: .note(.social, 9)) == "Note 9")
        #expect(try reread(place) == place)
        place.keep(String(repeating: "a", count: KeptPlace.maximumWordsBytes + 1), for: .note(.social, 20))
        #expect(place.words(for: .note(.social, 20)) == "Note 20")
    }

    @Test func thePageReopensOnceWithinTheHour() throws {
        var place = KeptPlace()
        place.leave(tab: "growth", step: false, now: now)
        var kept = try reread(place)
        let page = kept.takePage(now: now + 3_599)
        #expect(page?.tab == "growth" && page?.step == false)
        #expect(kept.takePage(now: now) == nil)
        var late = place
        #expect(late.takePage(now: now + 3_600) == nil)
        var back = place
        #expect(back.takePage(now: now - 60) == nil)
    }

    @Test func aBrokenFileIsAnEmptyOne() {
        #expect(KeptPlace.read(nil) == KeptPlace())
        #expect(KeptPlace.read(Data("{".utf8)) == KeptPlace())
        #expect(KeptPlace.read(Data(count: KeptPlace.maximumBytes + 1)) == KeptPlace())
    }
}
