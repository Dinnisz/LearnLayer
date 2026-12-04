// Generates LearnLayer/Resources/Sample.pdf, a one-page test document with a
// kinematics equation at a known position (the step 2 fixed test zone).
// Usage: swift Tools/make-sample-pdf.swift LearnLayer/Resources/Sample.pdf

import AppKit
import CoreText

let output = URL(fileURLWithPath: CommandLine.arguments[1])
var mediaBox = CGRect(x: 0, y: 0, width: 595, height: 842) // A4
let context = CGContext(output as CFURL, mediaBox: &mediaBox, nil)!
context.beginPDFPage(nil)

func draw(_ text: NSAttributedString, in rect: CGRect) {
    let framesetter = CTFramesetterCreateWithAttributedString(text)
    let path = CGPath(rect: rect, transform: nil)
    let frame = CTFramesetterCreateFrame(framesetter, CFRange(), path, nil)
    CTFrameDraw(frame, context)
}

func text(_ string: String, font: NSFont, alignment: NSTextAlignment = .natural) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment
    paragraph.lineSpacing = 4
    return NSAttributedString(string: string, attributes: [
        .font: font, .foregroundColor: NSColor.black, .paragraphStyle: paragraph,
    ])
}

let body = NSFont(name: "Times New Roman", size: 13)!
let italic = NSFont(name: "Times New Roman Italic", size: 22)!
let heading = NSFont(name: "Times New Roman Bold", size: 20)!

draw(text("2.3  Uniformly accelerated motion", font: heading), in: CGRect(x: 72, y: 720, width: 451, height: 40))
draw(text("""
A car starts from position x₀ with initial velocity v₀ and speeds up with a \
constant acceleration a. Its position at time t is given by the equation below. \
The term in t² is what makes the graph of position against time a parabola \
rather than a straight line.
""", font: body), in: CGRect(x: 72, y: 600, width: 451, height: 110))

// The equation. Its box is printed so the app can use it as the test zone.
let equationRect = CGRect(x: 172, y: 530, width: 251, height: 44)
draw(text("x(t) = x₀ + v₀t + ½at²", font: italic, alignment: .center), in: equationRect)

draw(text("""
When a is positive the car speeds up and the curve bends upwards; when a is \
negative it slows down and the curve bends the other way. Doubling a doubles \
the extra distance covered at every instant.
""", font: body), in: CGRect(x: 72, y: 400, width: 451, height: 110))

context.endPDFPage()
context.closePDF()
print("Equation box (PDF points, origin bottom-left): \(equationRect)")
