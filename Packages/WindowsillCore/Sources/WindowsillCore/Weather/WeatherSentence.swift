import Foundation

extension WeatherCondition {
    /// How the weather reads in a sentence: "snowing", "foggy", "clear".
    public var sentencePhrase: String {
        switch self {
        case .clear: "clear"
        case .partlyCloudy: "partly cloudy"
        case .overcast: "overcast"
        case .fog: "foggy"
        case .drizzle: "drizzling"
        case .rain: "raining"
        case .heavyRain: "pouring"
        case .freezingRain: "sleeting"
        case .snow: "snowing"
        case .heavySnow: "snowing hard"
        case .thunderstorm: "stormy"
        }
    }
}

public enum WeatherSentence {
    /// "It’s −2° and snowing in Oslo." Leaves out what it doesn't know.
    public static func make(condition: WeatherCondition, temperature: String?, place: String?) -> String {
        var sentence = "It’s "
        if let temperature { sentence += "\(temperature) and " }
        sentence += condition.sentencePhrase
        if let place, !place.isEmpty { sentence += " in \(place)" }
        return sentence + "."
    }
}
