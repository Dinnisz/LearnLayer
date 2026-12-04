// Generates the test PDFs in Tools/TestPDFs: one page each on sinusoids,
// kinematics with a worked example, and integrals with exponential decay.
// Usage: swift Tools/make-test-pdfs.swift Tools/TestPDFs

import AppKit
import CoreText

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1])

enum Block {
    case heading(String)
    case paragraph(String)
    case equation(String)
}

let body = NSFont(name: "Times New Roman", size: 13)!
let heading = NSFont(name: "Times New Roman Bold", size: 20)!
let maths = NSFont(name: "Times New Roman Italic", size: 22)!

func attributed(_ string: String, font: NSFont, centred: Bool) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = centred ? .center : .natural
    paragraph.lineSpacing = 4
    return NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: paragraph])
}

func makePDF(named name: String, blocks: [Block]) {
    var mediaBox = CGRect(x: 0, y: 0, width: 595, height: 842)
    let url = outputDirectory.appendingPathComponent(name)
    let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil)!
    context.beginPDFPage(nil)
    var top: CGFloat = 770
    for block in blocks {
        let (text, height): (NSAttributedString, CGFloat) = switch block {
        case .heading(let string): (attributed(string, font: heading, centred: false), 40)
        case .paragraph(let string): (attributed(string, font: body, centred: false), 0)
        case .equation(let string): (attributed(string, font: maths, centred: true), 44)
        }
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let width: CGFloat = 451
        let fitted = height > 0 ? height : CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter, CFRange(), nil, CGSize(width: width, height: .greatestFiniteMagnitude), nil
        ).height + 4
        let rect = CGRect(x: 72, y: top - fitted, width: width, height: fitted)
        CTFrameDraw(CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: rect, transform: nil), nil), context)
        top -= fitted + 22
    }
    context.endPDFPage()
    context.closePDF()
    print("Wrote \(url.lastPathComponent)")
}

makePDF(named: "trig.pdf", blocks: [
    .heading("1.4  Sinusoidal functions"),
    .paragraph("Many periodic phenomena, from sound waves to tides, are described by a sine function. Its general form has three parameters: the amplitude A, the angular frequency ω and the phase φ."),
    .equation("y = A sin(ωx + φ)"),
    .paragraph("The amplitude stretches the curve vertically. The angular frequency squeezes it horizontally, so one full cycle takes a period"),
    .equation("T = 2π/ω"),
    .paragraph("For example, the function below has amplitude 3 and repeats every π units."),
    .equation("f(x) = 3 sin(2x)"),
])

makePDF(named: "kinematics.pdf", blocks: [
    .heading("2.3  Uniformly accelerated motion"),
    .paragraph("A car starts from position x₀ with initial velocity v₀ and speeds up with a constant acceleration a. Its velocity grows linearly with time,"),
    .equation("v(t) = v₀ + at"),
    .paragraph("and its position is given by"),
    .equation("x(t) = x₀ + v₀t + ½at²"),
    .heading("Worked example"),
    .paragraph("A car moving at 5 m/s accelerates at 2 m/s² for 4 s. How far does it travel? Taking x₀ = 0:"),
    .equation("x = 0 + 5·4 + ½·2·4²"),
    .equation("x = 20 + 16"),
    .equation("x = 36 m"),
])

makePDF(named: "integral_area.pdf", blocks: [
    .heading("5.1  Area under a curve"),
    .paragraph("The definite integral of a function measures the signed area between its graph and the horizontal axis. For a parabola,"),
    .equation("∫₀² x² dx = 8/3"),
    .paragraph("More generally, the area from 0 up to any point b grows like the cube of b:"),
    .equation("A(b) = b³/3"),
    .heading("Exponential decay"),
    .paragraph("A radioactive sample with N₀ nuclei decays at a rate proportional to how many remain, so the number left after time t is"),
    .equation("N(t) = N₀e^(−kt)"),
    .paragraph("The time for half of the sample to decay, the half-life, follows from setting N = N₀/2:"),
    .equation("t½ = ln2/k"),
])

makePDF(named: "exam.pdf", blocks: [
    .heading("Test 1 – Electrostatics"),
    .paragraph("Group I – 5 points"),
    .paragraph("Consider a thin circular disc of radius R in the xOy plane, centred at the origin, with a uniform surface charge density σ."),
    .paragraph("I.1) (2 pts) Find the electric potential at a point P on the z axis."),
    .paragraph("I.2) (2 pts) Find the electric field at the same point P."),
    .paragraph("I.3) (1 pt) Check the discontinuity of the field across the disc and sketch E_z and V as functions of z."),
    .paragraph("Group II – 5 points"),
    .paragraph("Consider an infinite cylinder of radius R with a uniform surface charge density σ."),
    .paragraph("II.1) (2 pts) Using Gauss's law, find the electric field inside (r < R) and outside (r > R) the cylinder."),
    .paragraph("II.2) (1 pt) Find the potential difference between a point outside (r > R) and a point inside (r < R)."),
])
