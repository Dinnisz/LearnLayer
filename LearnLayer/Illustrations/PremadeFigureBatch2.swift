//
//  PremadeFigureBatch2.swift
//  LearnLayer
//

import Foundation

/// Animated premade figures for electromagnetism and optics. Same contract as the
/// calculus and algorithm figures: the model gives `{ "type", "params" }`, the app
/// does the physics and draws; wrong or missing params return nil so free-form runs.
extension PremadeFigure {
    enum Batch2Kind: String, CaseIterable {
        // Electromagnetism
        case electricFieldLines, equipotentials, parallelPlates, magneticField, lorentzForce
        case faradayLenz, rcCircuitCurve, acSignal
        // Optics
        case mirrorRays, lensRays, refraction, prismDispersion, doubleSlit, emSpectrum
    }

    func compileBatch2(title: String, language: String) -> Illustration? {
        guard let kind = Batch2Kind(rawValue: type) else { return compileBatch3(title: title, language: language) }
        let scene: Illustration?
        switch kind {
        case .electricFieldLines: scene = compileElectricFieldLines(title: title, language: language)
        case .equipotentials: scene = compileEquipotentials(title: title, language: language)
        case .parallelPlates: scene = compileParallelPlates(title: title, language: language)
        case .magneticField: scene = compileMagneticFieldFigure(title: title, language: language)
        case .lorentzForce: scene = compileLorentzForce(title: title, language: language)
        case .faradayLenz: scene = compileFaradayLenz(title: title, language: language)
        case .rcCircuitCurve: scene = compileRCCurve(title: title, language: language)
        case .acSignal: scene = compileACSignal(title: title, language: language)
        case .mirrorRays: scene = compileMirrorRays(title: title, language: language)
        case .lensRays: scene = compileLensRays(title: title, language: language)
        case .refraction: scene = compileRefraction(title: title, language: language)
        case .prismDispersion: scene = compilePrismDispersion(title: title, language: language)
        case .doubleSlit: scene = compileDoubleSlit(title: title, language: language)
        case .emSpectrum: scene = compileEMSpectrum(title: title, language: language)
        }
        // A figure the renderer could not draw is not offered: free-form runs instead.
        guard let scene, CompiledIllustration(scene).isDrawable, !scene.elements.isEmpty else { return nil }
        if scene.parameters?.isEmpty == false { return tagged(scene) }
        return scene
    }

    /// One worked sample of every batch 2 type and its variants.
    static let batch2Gallery: [PremadeFigure] = [
        sample("electricFieldLines", #"{"kind": "positive"}"#),
        sample("electricFieldLines", #"{"kind": "negative"}"#),
        sample("electricFieldLines", #"{"kind": "dipole"}"#),
        sample("electricFieldLines", #"{"kind": "dipole", "q": 2, "q2": 1}"#),
        sample("electricFieldLines", #"{"kind": "like"}"#),
        sample("equipotentials", #"{"kind": "positive"}"#),
        sample("equipotentials", #"{"kind": "dipole"}"#),
        sample("equipotentials", #"{"kind": "like"}"#),
        sample("parallelPlates", #"{"voltage": 100, "distance": 0.02}"#),
        sample("parallelPlates", #"{"voltage": 200, "distance": 0.04, "charge": "negative", "positivePlate": "bottom"}"#),
        sample("magneticField", #"{"kind": "wire", "current": "out"}"#),
        sample("magneticField", #"{"kind": "wire", "current": "in"}"#),
        sample("magneticField", #"{"kind": "loop"}"#),
        sample("magneticField", #"{"kind": "solenoid", "turns": 9}"#),
        sample("lorentzForce", #"{"charge": "positive", "field": "into"}"#),
        sample("lorentzForce", #"{"charge": "negative", "field": "into"}"#),
        sample("lorentzForce", #"{"charge": "positive", "field": "out"}"#),
        sample("faradayLenz", #"{"pole": "N", "motion": "approach"}"#),
        sample("faradayLenz", #"{"pole": "N", "motion": "recede"}"#),
        sample("faradayLenz", #"{"pole": "S", "motion": "approach"}"#),
        sample("rcCircuitCurve", #"{"mode": "both"}"#),
        sample("rcCircuitCurve", #"{"mode": "charge", "tau": 2, "V0": 10}"#),
        sample("acSignal", #"{"peak": 325, "frequency": 50}"#),
        sample("mirrorRays", #"{"kind": "plane", "objectDistance": 3}"#),
        sample("mirrorRays", #"{"kind": "concave", "focal": 2, "objectDistance": 5}"#),
        sample("mirrorRays", #"{"kind": "concave", "focal": 2, "objectDistance": 1}"#),
        sample("mirrorRays", #"{"kind": "convex", "focal": 2, "objectDistance": 4}"#),
        sample("lensRays", #"{"kind": "converging", "focal": 2, "objectDistance": 5}"#),
        sample("lensRays", #"{"kind": "converging", "focal": 2, "objectDistance": 1}"#),
        sample("lensRays", #"{"kind": "converging", "focal": 2, "objectDistance": 2}"#),
        sample("lensRays", #"{"kind": "diverging", "focal": 2, "objectDistance": 4}"#),
        sample("refraction", #"{"n1": 1, "n2": 1.5, "angle": 40}"#),
        sample("refraction", #"{"n1": 1.5, "n2": 1, "angle": 30}"#),
        sample("refraction", #"{"n1": 1.5, "n2": 1, "angle": 60}"#),
        sample("prismDispersion", #"{"incidence": 60}"#),
        sample("doubleSlit", #"{"wavelength": 600, "separation": 0.5, "screenDistance": 2}"#),
        sample("emSpectrum", #"{}"#),
    ]

    /// Every premade sample the debug gallery draws.
    static var galleryEverything: [PremadeFigure] { animatedGallery + batch2Gallery + batch3Gallery + batch4Gallery }
}
