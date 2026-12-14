import Foundation

/// Bild-Symbol eines Kinderprofils. Kinder, die noch nicht lesen, finden sich darüber im Nest wieder.
enum ChildAvatar: String, CaseIterable, Identifiable, Codable {
    case star
    case moon
    case hare
    case tortoise
    case fish
    case bird
    case leaf
    case paw

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .star: "star.fill"
        case .moon: "moon.stars.fill"
        case .hare: "hare.fill"
        case .tortoise: "tortoise.fill"
        case .fish: "fish.fill"
        case .bird: "bird.fill"
        case .leaf: "leaf.fill"
        case .paw: "pawprint.fill"
        }
    }

    var title: String {
        switch self {
        case .star: "Stern"
        case .moon: "Mond"
        case .hare: "Hase"
        case .tortoise: "Schildkröte"
        case .fish: "Fisch"
        case .bird: "Vogel"
        case .leaf: "Blatt"
        case .paw: "Pfote"
        }
    }
}

/// Feste Auswahl an Lieblingsthemen. Bewusst ohne Freitext: keine Marken, keine Figuren aus Film oder TV.
enum ChildTopic: String, CaseIterable, Identifiable, Codable {
    case forestAnimals
    case stars
    case diggers
    case dinosaurs
    case seaCreatures
    case space
    case farm
    case music
    case magic
    case trains

    var id: String { rawValue }

    var title: String {
        switch self {
        case .forestAnimals: "Waldtiere"
        case .stars: "Sterne"
        case .diggers: "Bagger"
        case .dinosaurs: "Dinosaurier"
        case .seaCreatures: "Meerestiere"
        case .space: "Weltraum"
        case .farm: "Bauernhof"
        case .music: "Musik"
        case .magic: "Zauberei"
        case .trains: "Eisenbahn"
        }
    }

    var systemImage: String {
        switch self {
        case .forestAnimals: "leaf.fill"
        case .stars: "star.fill"
        case .diggers: "wrench.and.screwdriver.fill"
        case .dinosaurs: "lizard.fill"
        case .seaCreatures: "fish.fill"
        case .space: "moon.stars.fill"
        case .farm: "carrot.fill"
        case .music: "music.note"
        case .magic: "wand.and.stars"
        case .trains: "tram.fill"
        }
    }
}
