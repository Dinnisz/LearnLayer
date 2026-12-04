// swift-tools-version: 5.6
//
// Local copy of microsoft/onnxruntime-swift-package-manager v1.19.2 (commit bbc428e1),
// kept in the repo because that GitHub repository is no longer available and
// download.onnxruntime.ai no longer serves the pod archive reliably.
//
// Only the `onnxruntime` product (Objective-C bindings + the C/C++ pod archive) is kept;
// the app does not use `onnxruntime_extensions`. Sources in objectivec/ are unchanged.
// The zip is the official pod archive, SHA-256
// 28787ee2f966a2c47eb293322c733c5dc4b5e3327cec321c1fe31a7c698edf68 (same checksum as upstream's Package.swift).
//
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License (see LICENSE).

import PackageDescription

let package = Package(
    name: "onnxruntime",
    platforms: [.iOS(.v13),
                .macOS(.v11)],
    products: [
        .library(name: "onnxruntime",
                 type: .static,
                 targets: ["OnnxRuntimeBindings"]),
    ],
    dependencies: [],
    targets: [
        .target(name: "OnnxRuntimeBindings",
                dependencies: ["onnxruntime"],
                path: "objectivec",
                exclude: ["ReadMe.md", "format_objc.sh",
                          "ort_checkpoint.mm",
                          "ort_checkpoint_internal.h",
                          "ort_training_session_internal.h",
                          "ort_training_session.mm",
                          "include/ort_checkpoint.h",
                          "include/ort_training_session.h",
                          "include/onnxruntime_training.h"],
                cxxSettings: [
                    .define("SPM_BUILD"),
                ]),
        .binaryTarget(name: "onnxruntime",
                      path: "pod-archive-onnxruntime-c-1.19.2.zip"),
    ],
    cxxLanguageStandard: .cxx17
)
