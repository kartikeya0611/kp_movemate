// Draws what an exercise lights, from data/body-drawing.json: front on the left, back on the right.
// Runs on the Mac, without the app or a simulator. From the repo root:
//   swift .claude/skills/adding-an-exercise/scripts/render-target.swift "outerQuad,mainGlutes" target.png
import CoreGraphics
import Foundation
import ImageIO

struct Drawing: Decodable {
    struct Shape: Decodable {
        let d: String
        let part, cut, inside, outside: String?
    }
    struct Picture: Decodable {
        let outline: String
        let shapes: [Shape]
    }
    let front, back: Picture
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("render-target: \(message)\n".utf8))
    exit(1)
}

/// The drawing only uses M, L and C with their numbers, and Z.
func path(_ text: String) -> CGPath {
    let path = CGMutablePath()
    let scanner = Scanner(string: text)
    scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n")
    func point() -> CGPoint {
        guard let x = scanner.scanDouble(), let y = scanner.scanDouble() else { fail("bad numbers in the drawing") }
        return CGPoint(x: x, y: y)
    }
    var command = ""
    while !scanner.isAtEnd {
        if let letter = ["M", "L", "C", "Z"].first(where: { scanner.scanString($0) != nil }) {
            command = letter
            if command == "Z" { path.closeSubpath(); continue }
        }
        switch command {
        case "M": path.move(to: point()); command = "L"
        case "L": path.addLine(to: point())
        case "C":
            let first = point(), second = point()
            path.addCurve(to: point(), control1: first, control2: second)
        default: fail("unknown command in the drawing")
        }
    }
    return path
}

/// Each shape with its part; a split muscle becomes two, as in the app.
func pieces(_ picture: Drawing.Picture) -> [(part: String?, path: CGPath)] {
    picture.shapes.flatMap { shape -> [(String?, CGPath)] in
        let whole = path(shape.d)
        guard let cut = shape.cut else { return [(shape.part, whole)] }
        let line = path(cut)
        return [(shape.inside, whole.intersection(line)), (shape.outside, whole.subtracting(line))]
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count == 2 else {
    fail(#"give the parts and a file name, e.g. "lats,upperBack" target.png ("" lights nothing)"#)
}
let wanted = Set(arguments[0].split { ", ".contains($0) }.map(String.init))

let file = URL(filePath: #filePath)
    .appending(path: "../../../../../data/body-drawing.json").standardized
let drawing: Drawing
do {
    drawing = try JSONDecoder().decode(Drawing.self, from: Data(contentsOf: file))
} catch {
    fail("can't read \(file.path): \(error)")
}
let sides = [(drawing.front.outline, pieces(drawing.front)), (drawing.back.outline, pieces(drawing.back))]

let known = Set(sides.flatMap { $0.1.compactMap(\.part) })
let unknown = wanted.subtracting(known).sorted()
if !unknown.isEmpty {
    fail("unknown part \(unknown.joined(separator: ", ")). The parts are: \(known.sorted().joined(separator: ", "))")
}

// The drawing's space is 1024 x 1536 with y downwards; each side is drawn at half size.
let width = 1024, height = 768
let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
else { fail("can't make a picture") }

func fill(_ paths: [CGPath], _ rgb: Int) {
    for path in paths { context.addPath(path) }
    context.setFillColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                         blue: CGFloat(rgb & 255) / 255, alpha: 1)
    context.fillPath()
}

context.setFillColor(red: 0x0D / 255, green: 0x10 / 255, blue: 0x14 / 255, alpha: 1)
context.fill(CGRect(x: 0, y: 0, width: width, height: height))
context.translateBy(x: 0, y: CGFloat(height))
context.scaleBy(x: 0.5, y: -0.5)
for (outline, shapes) in sides {
    fill([path(outline)], 0x232B35)
    fill(shapes.map(\.path), 0x36414E)
    fill(shapes.filter { $0.part.map(wanted.contains) ?? false }.map(\.path), 0xFF6A3D)
    context.translateBy(x: 1024, y: 0)
}

let output = URL(filePath: arguments[1])
guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil)
else { fail("can't write \(output.path)") }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fail("can't write \(output.path)") }
print("\(output.path): front and back, lit: \(wanted.isEmpty ? "nothing" : wanted.sorted().joined(separator: ", "))")
