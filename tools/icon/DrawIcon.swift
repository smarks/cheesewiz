// Draws the app icon, a wedge of cheese on a notebook with a cloth spine, in the colors
// of the Notebook theme. After changing the drawing or the theme, run from the repository:
//
//   swift run --package-path tools/icon DrawIcon CheeseWiz/Assets.xcassets/AppIcon.appiconset
import CheeseWizCore
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The drawing is laid out on a square this wide, whatever size it is drawn at.
let canvasSide: CGFloat = 1024

struct IconColors {
    /// Nothing for the dark icon, because iOS puts its own background behind that one.
    var paper: CGColor?
    var ruledLine: CGColor
    var spine: CGColor
    var outline: CGColor
    var topRind: CGColor
    var sideRind: CGColor
    var paste: CGColor

    static let light = IconColors(
        paper: themeColor(\.paper, .light),
        ruledLine: themeColor(\.rule, .light),
        spine: themeColor(\.accent, .light),
        outline: themeColor(\.ink, .light),
        topRind: themeColor(\.accent, .dark),
        sideRind: themeColor(\.accent, .light),
        paste: themeColor(\.chipFill, .light)
    )

    static let dark = IconColors(
        paper: nil,
        ruledLine: themeColor(\.rule, .dark),
        spine: light.spine,
        outline: themeColor(\.paper, .dark),
        topRind: light.topRind,
        sideRind: light.sideRind,
        paste: light.paste
    )

    /// iOS colors this one itself, from how light each gray is.
    static let tinted = IconColors(
        paper: CGColor(gray: 0, alpha: 1),
        ruledLine: gray(dark.ruledLine),
        spine: gray(dark.spine),
        outline: CGColor(gray: 0, alpha: 1),
        topRind: gray(dark.topRind),
        sideRind: gray(dark.sideRind),
        paste: gray(dark.paste)
    )

    private static func themeColor(
        _ name: KeyPath<Theme.Colors, ThemeColor>, _ scheme: ColorScheme
    ) -> CGColor {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let color = Theme.notebook.colors[keyPath: name]
            .resolve(in: environment).resolve(in: environment)
        return CGColor(
            srgbRed: CGFloat(color.red), green: CGFloat(color.green),
            blue: CGFloat(color.blue), alpha: 1)
    }

    private static func gray(_ color: CGColor) -> CGColor {
        color.converted(
            to: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!,
            intent: .defaultIntent, options: nil)!
    }
}

/// A wedge cut from a wheel, seen from above and in front. The wheel is an ellipse around
/// the wedge's tip; angles are in radians, clockwise from the right.
struct Wedge {
    let tip = CGPoint(x: 236, y: 318)
    let radius: CGFloat = 690
    let flattening: CGFloat = 0.52
    let height: CGFloat = 210
    let backAngle: CGFloat = -0.20
    let frontAngle: CGFloat = 0.86

    var frontCorner: CGPoint { rim(at: frontAngle) }

    func rim(at angle: CGFloat) -> CGPoint {
        CGPoint(
            x: tip.x + radius * cos(angle),
            y: tip.y + radius * flattening * sin(angle))
    }

    func lowered(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: point.y + height)
    }

    func rimPoints(from start: CGFloat, to end: CGFloat) -> [CGPoint] {
        stride(from: 0, through: 1, by: 0.02).map { rim(at: start + (end - start) * $0) }
    }

    var top: CGPath { outline([tip] + rimPoints(from: backAngle, to: frontAngle)) }

    var cutFace: CGPath {
        outline([tip, frontCorner, lowered(frontCorner), lowered(tip)])
    }

    /// The rim behind angle 0 is hidden by the wedge itself.
    var side: CGPath {
        let visibleRim = rimPoints(from: 0, to: frontAngle)
        return outline(visibleRim + visibleRim.reversed().map(lowered))
    }

    /// Circles lying on the cut face: `along` runs from the tip to the front corner and
    /// `down` from the top edge to the bottom one, both from 0 to 1.
    func eye(along: CGFloat, down: CGFloat, radius eyeRadius: CGFloat) -> CGPath {
        let slope = (frontCorner.y - tip.y) / (frontCorner.x - tip.x)
        let centerX = tip.x + along * (frontCorner.x - tip.x)
        let centerY = tip.y + along * (frontCorner.y - tip.y) + down * height
        var ontoFace = CGAffineTransform(
            a: 0.86, b: 0.86 * slope, c: 0, d: 1, tx: centerX, ty: centerY)
        return CGPath(
            ellipseIn: CGRect(
                x: -eyeRadius, y: -eyeRadius, width: 2 * eyeRadius, height: 2 * eyeRadius),
            transform: &ontoFace)
    }

    private func outline(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }
}

func drawIcon(in context: CGContext, colors: IconColors) {
    if let paper = colors.paper {
        context.setFillColor(paper)
        context.fill(CGRect(x: 0, y: 0, width: canvasSide, height: canvasSide))
    }

    context.setFillColor(colors.ruledLine)
    for lineY in stride(from: 172, to: canvasSide, by: 136) {
        context.fill(CGRect(x: 0, y: lineY, width: canvasSide, height: 10))
    }
    context.setFillColor(colors.spine)
    context.fill(CGRect(x: 0, y: 0, width: 128, height: canvasSide))

    let wedge = Wedge()
    context.setLineJoin(.round)
    context.setLineWidth(26)
    context.setStrokeColor(colors.outline)

    func paint(_ path: CGPath, _ color: CGColor) {
        context.setFillColor(color)
        context.addPath(path)
        context.drawPath(using: .fillStroke)
    }
    paint(wedge.side, colors.sideRind)
    paint(wedge.cutFace, colors.paste)
    context.setFillColor(colors.topRind)
    for eye in [
        wedge.eye(along: 0.30, down: 0.62, radius: 38),
        wedge.eye(along: 0.56, down: 0.36, radius: 50),
        wedge.eye(along: 0.80, down: 0.70, radius: 34),
    ] {
        context.addPath(eye)
        context.fillPath()
    }
    paint(wedge.top, colors.topRind)
}

enum Shape {
    /// iOS cuts the corners itself.
    case fullSquare
    /// The Mac icon brings its own rounded square, with the margin Apple's template has.
    case roundedSquare
}

func writeIcon(
    named name: String, side: Int, colors: IconColors, shape: Shape, to folder: URL
) throws {
    let isOpaque = shape == .fullSquare && colors.paper != nil
    let alpha: CGImageAlphaInfo = isOpaque ? .noneSkipLast : .premultipliedLast
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue)!
    // Work from the top down.
    context.translateBy(x: 0, y: CGFloat(side))
    context.scaleBy(x: CGFloat(side) / canvasSide, y: -CGFloat(side) / canvasSide)

    if shape == .roundedSquare {
        let margin: CGFloat = 100
        let body = CGRect(x: 0, y: 0, width: canvasSide, height: canvasSide)
            .insetBy(dx: margin, dy: margin)
        context.addPath(
            CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil))
        context.clip()
        context.translateBy(x: margin, y: margin)
        context.scaleBy(x: body.width / canvasSide, y: body.height / canvasSide)
    }
    drawIcon(in: context, colors: colors)

    let file = folder.appending(path: "\(name).png")
    let type = UTType.png.identifier as CFString
    guard let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(file as CFURL, type, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

@main
enum DrawIcon {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            FileHandle.standardError.write(Data("usage: DrawIcon <AppIcon.appiconset>\n".utf8))
            exit(2)
        }
        let folder = URL(filePath: CommandLine.arguments[1])
        for (name, colors) in [
            ("light", IconColors.light), ("dark", .dark), ("tinted", .tinted),
        ] {
            try writeIcon(
                named: "ios-\(name)", side: 1024, colors: colors, shape: .fullSquare, to: folder)
        }
        for side in [16, 32, 64, 128, 256, 512, 1024] {
            try writeIcon(
                named: "mac-\(side)", side: side, colors: .light, shape: .roundedSquare,
                to: folder)
        }
    }
}
