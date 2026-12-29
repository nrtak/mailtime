import ActivityKit
import SwiftUI
import UIKit

enum TallyfoxBrand {
    static let shortName = "Tallyfox"
    static let fullName = "Tallyfox Expense & Budgeting"
}

// Shared by the app, the quick widget and the dinner Live Activity.
enum TallyfoxOrange {
    static let fill = Color(red:1, green:0.510, blue:0.275)
    static let ink = Color(red:0.224, green:0.098, blue:0.024)
    static let link = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red:1, green:0.678, blue:0.475, alpha:1)
            : UIColor(red:0.655, green:0.235, blue:0.043, alpha:1)
    })
    static let card = LinearGradient(
        colors:[Color(red:1, green:0.737, blue:0.529), Color(red:1, green:0.580, blue:0.349),
                Color(red:1, green:0.475, blue:0.255)],
        startPoint:.topLeading, endPoint:.bottomTrailing)
}

struct DinnerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var remaining:Int
        var total:Int
    }
    var session:String
}
