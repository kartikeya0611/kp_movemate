import CoreGraphics

/// Reads the little of SVG's path language the body drawing uses: M, L, C and Z, all absolute.
public enum PathReader {
    public enum Failure: Error, Equatable {
        case unknownCommand(Character)
        case badNumbers
    }

    public static func path(_ text: String) throws -> CGPath {
        let path = CGMutablePath()
        var command: Character = " "
        var numbers: [CGFloat] = []
        var digits = ""

        func endNumber() throws {
            guard !digits.isEmpty else { return }
            guard let number = Double(digits) else { throw Failure.badNumbers }
            digits = ""
            numbers.append(number)

            // A command takes as many groups of numbers as follow it.
            switch command {
            case "M" where numbers.count == 2:
                path.move(to: CGPoint(x: numbers[0], y: numbers[1]))
                // Further pairs after a move are lines.
                command = "L"
            case "L" where numbers.count == 2:
                guard !path.isEmpty else { throw Failure.badNumbers }
                path.addLine(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "C" where numbers.count == 6:
                guard !path.isEmpty else { throw Failure.badNumbers }
                path.addCurve(
                    to: CGPoint(x: numbers[4], y: numbers[5]),
                    control1: CGPoint(x: numbers[0], y: numbers[1]),
                    control2: CGPoint(x: numbers[2], y: numbers[3])
                )
            case "M", "L", "C":
                return
            default:
                throw Failure.badNumbers
            }
            numbers = []
        }

        /// A command may not be left with some of its numbers.
        func endCommand() throws {
            try endNumber()
            guard numbers.isEmpty else { throw Failure.badNumbers }
        }

        for character in text.utf8.lazy.map({ Character(UnicodeScalar($0)) }) {
            switch character {
            case "0"..."9", ".":
                digits.append(character)
            case "-":
                try endNumber()
                digits = "-"
            case " ", ",", "\n":
                try endNumber()
            case "M", "L", "C":
                try endCommand()
                command = character
            case "Z":
                try endCommand()
                command = " "
                path.closeSubpath()
            default:
                throw Failure.unknownCommand(character)
            }
        }
        try endCommand()
        return path
    }
}
