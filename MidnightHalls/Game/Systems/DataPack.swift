import SpriteKit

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

enum Pack {
    static func load<T: Decodable>(_ name: String, as type: T.Type) -> T {
        let bundle = Bundle.main
        let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "DataPack")
               ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "DataPack/maps")
               ?? bundle.url(forResource: name, withExtension: "json")
        guard let url else { fatalError("Missing JSON: \(name).json") }
        do { return try JSONDecoder().decode(T.self, from: Data(contentsOf: url)) }
        catch { fatalError("Decode failed \(name): \(error)") }
    }
}

enum TilesetFactory {
    static func makeTileSet(textureName: String?, columns: Int, rows: Int, tileSize: Int) -> SKTileSet {
        let size = CGSize(width: tileSize, height: tileSize)
        guard let textureName, UIImage(named: textureName) != nil else {
            let def = SKTileDefinition(texture: SKTexture(), size: size)
            return SKTileSet(tileGroups: [SKTileGroup(tileDefinition: def)], tileSetType: .grid)
        }
        let sheet = SKTexture(imageNamed: textureName)
        var groups: [SKTileGroup] = []
        let uW = 1.0 / CGFloat(columns), uH = 1.0 / CGFloat(rows)
        for row in 0..<rows {
            for col in 0..<columns {
                let rect = CGRect(x: CGFloat(col)*uW, y: CGFloat(rows-1-row)*uH, width: uW, height: uH)
                groups.append(SKTileGroup(tileDefinition: SKTileDefinition(texture: SKTexture(rect: rect, in: sheet), size: size)))
            }
        }
        return SKTileSet(tileGroups: groups, tileSetType: .grid)
    }
}