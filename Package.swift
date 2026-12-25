// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "NovelStudio", platforms: [.iOS(.v17)],
    products: [.library(name: "NovelStudio", type: .dynamic, targets: ["NovelStudio"])],
    targets: [.target(name: "NovelStudio")])
