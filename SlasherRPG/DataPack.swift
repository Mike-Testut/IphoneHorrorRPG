//
//  DataPack.swift
//  SlasherRPG
//
//  Created by Michael Testut on 8/9/25.
//

import SpriteKit

// MARK: - Codable models

struct MapObject: Codable {
    let c: Int
    let r: Int
    let type: String?   // "locker", "encounter", etc.
    let level: Int?     // optional difficulty
}

struct MapLayer: Codable {
    let name: String
    let data: [Int]?        // tile indices, row-major; -1 = empty
    let objects: [MapObject]?
    let collidable: Bool?
}

struct TileSheet: Codable {
    let image: String?      // "school_tiles"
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
    let stats: Stats   // from Core.swift
    let moves: [String] // MoveID raw values
}

struct MoveFile: Codable {
    let id: String        // MoveID raw
    let name: String
    let description: String
}

// MARK: - Loader

enum Pack {
    static func load<T: Decodable>(_ name: String, as type: T.Type) -> T {
        let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "DataPack")!
        let data = try! Data(contentsOf: url)
        return try! JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - Tileset factory

enum TilesetFactory {
    static func makeTileSet(textureName: String?, columns: Int, rows: Int, tileSize: Int) -> SKTileSet {
        if let textureName = textureName,
           let tex = SKTexture(imageNamed: textureName).cgImage() {
            // slice spritesheet into tile groups
            let ts = SKTileSet(tileGroups: [], tileSetType: .grid)
            var groups: [SKTileGroup] = []
            let w = tex.width / columns
            let h = tex.height / rows
            let base = SKTexture(cgImage: tex)
            for j in 0..<rows {
                for i in 0..<columns {
                    let rect = CGRect(x: CGFloat(i*w)/CGFloat(tex.width),
                                      y: CGFloat(j*h)/CGFloat(tex.height),
                                      width: CGFloat(w)/CGFloat(tex.width),
                                      height: CGFloat(h)/CGFloat(tex.height))
                    let sub = SKTexture(rect: rect, in: base)
                    let def = SKTileDefinition(texture: sub, size: CGSize(width: tileSize, height: tileSize))
                    let group = SKTileGroup(tileDefinition: def)
                    groups.append(group)
                }
            }
            ts.tileGroups = groups
            return ts
        } else {
            // fallback: one “blank” group so code still runs
            let def = SKTileDefinition(texture: SKTexture(), size: CGSize(width: tileSize, height: tileSize))
            let group = SKTileGroup(tileDefinition: def)
            return SKTileSet(tileGroups: [group], tileSetType: .grid)
        }
    }
}

private extension SKTexture {
    func cgImage() -> CGImage? {
        // SKTexture has cgImage() in modern SDKs; if not, render into context
        return self.cgImage()
    }
}

