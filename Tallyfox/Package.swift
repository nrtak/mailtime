// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CalicoLedger",
    platforms: [.iOS(.v17), .macOS(.v13)],
    targets: [
        .target(name:"CalicoLedger",path:".",
                exclude:["Assets.xcassets","Tests","Widgets","Info.plist","App.swift","Activity.swift","Editor.swift","People.swift","Planning.swift","Shortcuts.swift","TableSession.swift","CalicoSplit.xcodeproj"],
                sources:["Ledger.swift"]),
        .testTarget(name:"LedgerTests",dependencies:["CalicoLedger"],path:"Tests")
    ]
)
