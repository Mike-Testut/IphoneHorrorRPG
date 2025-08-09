import SpriteKit

// MARK: - Codable models

struct MapObject: Codable {
    let c: Int
    let r: Int
    let type: String?
    let level: Int?
    let qty: Int?
}

struct MapLayer: Codable {
    let name: String
    let data: [Int]?
    let objects: [MapObject]?
    let collidable: Bool?
}

struct TileSheet: Codable {
    let image: String?
    let columns: Int
    let rows: Int
    let tileSize: Int
}

struct MapFile: Codable {
    let cols: Int
    let rows: Int
    let tileSize: Int
    let tileset: TileSheet
    let layers: [MapLayer]
}

struct ActorFile: Codable {
    let id: String
    let name: String
    let isPlayer: Bool
    let hp: Int
    let maxHP: Int
    let stats: Stats
    let moves: [String]
}

struct MoveFile: Codable {
    let id: String
    let name: String
    let description: String
}

// MARK: - JSON loader

enum Pack {
    static func load<T: Decodable>(_ name: String, as type: T.Type) -> T {
        let bundle = Bundle.main
        let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "DataPack")
               ?? bundle.url(forResource: name, withExtension: "json")
        guard let url else {
            fatalError("Missing JSON resource: \(name).json (ensure it’s in the target and in DataPack/ or bundle root)")
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            fatalError("Failed to decode \(name).json: \(error)")
        }
    }
}

// MARK: - Tileset factory

enum TilesetFactory {
    static func makeTileSet(textureName: String?, columns: Int, rows: Int, tileSize: Int) -> SKTileSet {
        let size = CGSize(width: tileSize, height: tileSize)
        guard let textureName, UIImage(named: textureName) != nil else {
            let def = SKTileDefinition(texture: SKTexture(), size: size)
            let group = SKTileGroup(tileDefinition: def)
            return SKTileSet(tileGroups: [group], tileSetType: .grid)
        }
        let sheet = SKTexture(imageNamed: textureName)
        var groups: [SKTileGroup] = []
        let uW = 1.0 / CGFloat(columns)
        let uH = 1.0 / CGFloat(rows)
        for row in 0..<rows {
            for col in 0..<columns {
                let x = CGFloat(col) * uW
                let y = CGFloat(rows - 1 - row) * uH
                let rect = CGRect(x: x, y: y, width: uW, height: uH)
                let sub = SKTexture(rect: rect, in: sheet)
                let def = SKTileDefinition(texture: sub, size: size)
                groups.append(SKTileGroup(tileDefinition: def))
            }
        }
        return SKTileSet(tileGroups: groups, tileSetType: .grid)
    }
}