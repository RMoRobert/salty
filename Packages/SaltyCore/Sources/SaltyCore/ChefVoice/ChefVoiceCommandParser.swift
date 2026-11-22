//
//  ChefVoiceCommandParser.swift
//  SaltyCore
//
//  Turns one transcribed utterance into a Chef View command, or nothing.
//
//  The rule that keeps a kitchen conversation from driving the recipe: the WHOLE utterance must be a
//  command phrase. "Next" and "go back" fire; "next we add the garlic" does not. The only extra words
//  allowed are framing that makes a command more deliberate, never less:
//
//  - a leading "Salty" ("Salty, next", "Hey Salty, go back", "OK Salty, step four");
//  - a trailing "in Salty" or "please" ("next step in Salty", the shape a Siri phrase takes);
//  - leading fillers ("um", "okay", "alright").
//
//  Repeating a step command in one breath repeats it ("next next", "previous step, previous step"):
//  the recognizer hears that as a single utterance, so the count has to come from here. Only Next
//  and Back repeat; saying "step 3" twice still means step 3.
//
//  English only for now. The speech transcriber runs in an English locale while this is the case.
//
//  Pure and platform-independent so the phrase list, which is what silently regresses, is tested
//  without a microphone.
//

public enum ChefVoiceCommandParser {

    /// The command in `transcript`, if the whole utterance is one, with how many times it was said.
    public static func match(in transcript: String) -> ChefVoiceCommandMatch? {
        let words = strippingFraming(from: normalizedWords(transcript))
        guard !words.isEmpty else { return nil }

        if let count = repetitions(of: nextPhrases, in: words) {
            return ChefVoiceCommandMatch(command: .next, count: count)
        }
        if let count = repetitions(of: previousPhrases, in: words) {
            return ChefVoiceCommandMatch(command: .previous, count: count)
        }
        if readPhrases.contains(words) { return ChefVoiceCommandMatch(command: .readStep, count: 1) }
        if stopPhrases.contains(words) { return ChefVoiceCommandMatch(command: .stopListening, count: 1) }
        if let step = stepNumber(in: words) { return ChefVoiceCommandMatch(command: .goToStep(step), count: 1) }
        return nil
    }

    /// The command in `transcript`, ignoring how many times it was repeated.
    public static func command(in transcript: String) -> ChefVoiceCommand? {
        match(in: transcript)?.command
    }

    /// The most times one utterance may repeat a command. More is almost certainly not a count anyone
    /// meant, but it is still clearly that command, so it is capped rather than ignored.
    public static let maximumRepeatCount = 5

    /// Phrases handed to the speech recognizer as context, biasing it toward hearing these words
    /// (and "Salty" as the name rather than the adjective's misspellings).
    public static let contextualStrings: [String] = [
        "Salty", "Hey Salty", "next", "next step", "go back", "previous step",
        "go to step", "read step", "repeat", "what's the current step", "stop listening",
    ]

    // MARK: - Phrases

    private static let nextPhrases: Set<[String]> = [
        ["next"], ["next", "step"], ["next", "one"],
        ["go", "on"], ["go", "forward"],
        ["go", "to", "next", "step"], ["go", "to", "the", "next", "step"],
    ]

    private static let previousPhrases: Set<[String]> = [
        ["back"], ["go", "back"], ["back", "one"], ["step", "back"],
        ["back", "a", "step"], ["go", "back", "a", "step"], ["go", "back", "one"],
        ["previous"], ["previous", "step"], ["previous", "one"],
        ["go", "to", "previous", "step"], ["go", "to", "the", "previous", "step"],
    ]

    /// "Read / speak / repeat / say [me] [the | this | current | the current | this current] step"
    /// is generated rather than listed, because every hand-listed set missed a natural wording
    /// ("speak this step"). The question forms and the step-less forms are listed as they are.
    /// Apostrophes are dropped in normalization, so "what's" arrives as "whats".
    private static let readPhrases: Set<[String]> = {
        let verbs = ["read", "speak", "repeat", "say"]
        let recipients: [[String]] = [[], ["me"]]
        let determiners: [[String]] = [
            [], ["the"], ["this"], ["current"], ["the", "current"], ["this", "current"],
        ]
        var phrases: Set<[String]> = []
        for verb in verbs {
            for recipient in recipients {
                for determiner in determiners {
                    phrases.insert([verb] + recipient + determiner + ["step"])
                }
            }
        }
        phrases.formUnion([
            ["read", "it"], ["read", "that"], ["read", "it", "again"], ["read", "that", "again"],
            ["repeat"], ["repeat", "that"], ["repeat", "it"],
            ["say", "that", "again"], ["say", "it", "again"],
            ["whats", "the", "current", "step"], ["what", "is", "the", "current", "step"],
            ["whats", "the", "step"], ["what", "is", "the", "step"],
            ["whats", "this", "step"], ["what", "is", "this", "step"],
            ["what", "step", "am", "i", "on"], ["which", "step", "am", "i", "on"],
        ])
        return phrases
    }()

    private static let stopPhrases: Set<[String]> = [
        ["stop", "listening"],
    ]

    /// Leading words that carry no meaning of their own. "hey" is here so "hey Salty" strips as
    /// filler + name.
    private static let fillers: Set<String> = [
        "um", "umm", "uh", "uhh", "er", "okay", "ok", "alright", "so", "hey",
    ]

    private static let appName = "salty"

    // MARK: - Normalization

    /// Lowercased words with punctuation dropped. Hyphens split ("twenty-one" → two words) and an
    /// apostrophe is dropped in place ("let's" → "lets"), which keeps contractions one word.
    static func normalizedWords(_ transcript: String) -> [String] {
        var cleaned = ""
        for character in transcript.lowercased() {
            if character.isLetter || character.isNumber {
                cleaned.append(character)
            } else if character == "'" || character == "’" {
                continue
            } else {
                cleaned.append(" ")
            }
        }
        return cleaned.split(separator: " ").map(String.init)
    }

    /// Removes the framing words the rule allows around a command: leading fillers and "Salty",
    /// trailing "please", "Salty" and "in Salty".
    static func strippingFraming(from words: [String]) -> [String] {
        var words = words[...]
        while let first = words.first, fillers.contains(first) || first == appName {
            words = words.dropFirst()
        }
        while let last = words.last {
            if last == "please" {
                words = words.dropLast()
            } else if last == appName {
                words = words.dropLast()
                if words.last == "in" { words = words.dropLast() }
            } else {
                break
            }
        }
        return Array(words)
    }

    // MARK: - Repeats

    /// How many phrases from `phrases`, back to back, make up exactly `words`: the fewest that do,
    /// so "go back go back" is two and never three. Nil when they don't.
    private static func repetitions(of phrases: Set<[String]>, in words: [String]) -> Int? {
        let lengths = Set(phrases.map(\.count))
        // fewest[i]: the fewest phrases that cover words[..<i] exactly.
        var fewest = [Int?](repeating: nil, count: words.count + 1)
        fewest[0] = 0
        for start in words.indices {
            guard let soFar = fewest[start] else { continue }
            for length in lengths where start + length <= words.count {
                if phrases.contains(Array(words[start..<(start + length)])) {
                    fewest[start + length] = min(fewest[start + length] ?? .max, soFar + 1)
                }
            }
        }
        return fewest[words.count].map { min($0, maximumRepeatCount) }
    }

    // MARK: - Step numbers

    /// "step four", "go to step 4", "step number twenty one".
    private static func stepNumber(in words: [String]) -> Int? {
        var rest = words[...]
        if rest.starts(with: ["go", "to"]) { rest = rest.dropFirst(2) }
        guard rest.first == "step" else { return nil }
        rest = rest.dropFirst()
        if rest.first == "number" { rest = rest.dropFirst() }
        guard let number = number(from: rest), number > 0 else { return nil }
        return number
    }

    /// A whole number from digits or English words, up to ninety-nine. Only in the step-number
    /// slot, where "to"/"too" and "for" can only mean two and four.
    static func number(from words: ArraySlice<String>) -> Int? {
        if words.count == 1, let word = words.first, let digits = Int(word) { return digits }
        guard let first = words.first else { return nil }
        if words.count == 1 { return units[first] ?? teens[first] ?? tens[first] }
        if words.count == 2, let ten = tens[first], let unit = units[words[words.startIndex + 1]] {
            return ten + unit
        }
        return nil
    }

    private static let units: [String: Int] = [
        "one": 1, "two": 2, "to": 2, "too": 2, "three": 3, "four": 4, "for": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9,
    ]
    private static let teens: [String: Int] = [
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
        "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
    ]
    private static let tens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70,
        "eighty": 80, "ninety": 90,
    ]
}
