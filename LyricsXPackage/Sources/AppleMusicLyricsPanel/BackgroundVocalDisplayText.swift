import Foundation
import LyricsCore

extension LyricsLine {
    /// The panel draws background vocals without the parentheses Apple Music
    /// wraps them in: the smaller font already marks the range, so the brackets
    /// only add noise. Removing them shortens the string, and every consumer
    /// downstream indexes `content` by character offset, so this type carries
    /// the mapping back into content coordinates instead of the bare text.
    struct BackgroundVocalDisplayText {
        /// What the panel should lay out.
        let text: String
        /// `characterMap[contentIndex]` is the offset of that character in
        /// `text`; the final entry maps the end of the line.
        private let characterMap: [Int]
        /// Whether the line carries any background-vocal span at all, even one
        /// whose brackets were left in place.
        let hasBackgroundVocalRoles: Bool

        static func make(from line: LyricsLine) -> BackgroundVocalDisplayText {
            let characters = line.content.map { $0 }
            let roles = line.attachments.ttmlRoles?.attributes ?? []
            let removable = removableParenIndices(in: characters, roles: roles)
            let hasBackgroundVocalRoles = roles.contains {
                $0.content == AppleMusicLyrics.NowPlayingLyricsLayoutPolicy.backgroundVocalRole
            }
            guard !removable.isEmpty else {
                return BackgroundVocalDisplayText(
                    text: line.content,
                    characterMap: Array(0 ... characters.count),
                    hasBackgroundVocalRoles: hasBackgroundVocalRoles
                )
            }

            var characterMap: [Int] = []
            characterMap.reserveCapacity(characters.count + 1)
            var display = ""
            display.reserveCapacity(line.content.count)
            for (index, character) in characters.enumerated() {
                characterMap.append(display.count)
                if !removable.contains(index) {
                    display.append(character)
                }
            }
            characterMap.append(display.count)
            return BackgroundVocalDisplayText(
                text: display,
                characterMap: characterMap,
                hasBackgroundVocalRoles: hasBackgroundVocalRoles
            )
        }

        /// The translation is drawn without timing geometry, so its brackets
        /// can simply go: on a duet line the parentheses sit around the echoed
        /// phrase and read as noise next to the shrunken font. Music keeps a
        /// space where the opening bracket was, so this does the same.
        static func translationWithoutBackgroundParens(_ translation: String) -> String {
            var stripped = ""
            stripped.reserveCapacity(translation.count)
            for character in translation {
                if openingParens.contains(character) {
                    stripped.append(" ")
                } else if !closingParens.contains(character) {
                    stripped.append(character)
                }
            }
            return stripped
                .replacingOccurrences(of: "  ", with: " ")
                .trimmingCharacters(in: .whitespaces)
        }

        func displayIndex(forContentIndex index: Int) -> Int {
            characterMap[min(max(index, 0), characterMap.count - 1)]
        }

        func displayRange(forContentRange range: Range<Int>) -> Range<Int> {
            let lower = displayIndex(forContentIndex: range.lowerBound)
            let upper = displayIndex(forContentIndex: range.upperBound)
            return lower ..< max(lower, upper)
        }

        /// Ranges that only covered removed characters collapse to nothing, so
        /// words and syllables that shrunk away are dropped rather than left as
        /// empty ranges the layout cannot draw.
        func remapped(
            _ timing: LyricsLine.Attachments.SynchronizedTextTiming?
        ) -> LyricsLine.Attachments.SynchronizedTextTiming? {
            guard let timing, !isEmptyRemoval else { return timing }
            let words = timing.words.compactMap { word -> LyricsLine.Attachments.SynchronizedTextTiming.Word? in
                let wordRange = displayRange(forContentRange: word.characterRange)
                guard wordRange.lowerBound < wordRange.upperBound else { return nil }
                let syllables = word.syllables.compactMap { syllable -> LyricsLine.Attachments.SynchronizedTextTiming.Syllable? in
                    let syllableRange = displayRange(forContentRange: syllable.characterRange)
                    guard syllableRange.lowerBound < syllableRange.upperBound else { return nil }
                    return LyricsLine.Attachments.SynchronizedTextTiming.Syllable(
                        characterRange: syllableRange,
                        timeRange: syllable.timeRange
                    )
                }
                return LyricsLine.Attachments.SynchronizedTextTiming.Word(
                    characterRange: wordRange,
                    timeRange: word.timeRange,
                    syllables: syllables
                )
            }
            guard !words.isEmpty else { return nil }
            return LyricsLine.Attachments.SynchronizedTextTiming(words: words, duration: timing.duration)
        }

        func remapped(_ entries: [AppleMusicLyrics.WordTimingEntry]) -> [AppleMusicLyrics.WordTimingEntry] {
            guard !isEmptyRemoval else { return entries }
            return entries.map { entry in
                AppleMusicLyrics.WordTimingEntry(
                    characterIndex: displayIndex(forContentIndex: entry.characterIndex),
                    timeOffset: entry.timeOffset
                )
            }
        }

        var isEmptyRemoval: Bool {
            characterMap.count - 1 == text.count
        }

        private static let openingParens: Set<Character> = ["(", "（"]
        private static let closingParens: Set<Character> = [")", "）"]

        /// Only the brackets that wrap a background-vocal span are removable:
        /// parentheses inside the sung text stay as written.
        private static func removableParenIndices(
            in characters: [Character],
            roles: [LyricsLine.Attachments.RangeAttribute.Attribute]
        ) -> Set<Int> {
            var indices: Set<Int> = []
            for role in roles where role.content == AppleMusicLyrics.NowPlayingLyricsLayoutPolicy.backgroundVocalRole {
                let range = role.range
                guard range.lowerBound >= 0,
                      range.upperBound <= characters.count,
                      range.lowerBound < range.upperBound
                else {
                    continue
                }
                if openingParens.contains(characters[range.lowerBound]) {
                    indices.insert(range.lowerBound)
                }
                if closingParens.contains(characters[range.upperBound - 1]) {
                    indices.insert(range.upperBound - 1)
                }
            }
            return indices
        }
    }
}
