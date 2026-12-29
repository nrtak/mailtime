import SwiftUI
import ActivityKit
import WidgetKit

@main struct TallyfoxWidgets: WidgetBundle {
    var body:some Widget {
        QuickWidget()
        DinnerActivity()
    }
}
struct QuickEntry:TimelineEntry { let date: Date }
struct QuickProvider:TimelineProvider {
    func placeholder(in context:Context) -> QuickEntry { QuickEntry(date:.now) }
    func getSnapshot(in context:Context,completion:@escaping (QuickEntry)->Void) { completion(placeholder(in:context)) }
    func getTimeline(in context:Context,completion:@escaping (Timeline<QuickEntry>)->Void) {
        completion(Timeline(entries:[placeholder(in:context)],policy:.never))
    }
}
struct QuickWidget:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"CalicoQuick",provider:QuickProvider()) { _ in
            QuickView().tint(TallyfoxOrange.link).containerBackground(.fill.tertiary,for:.widget)
        }.configurationDisplayName("Quick split").description("Start a split or open a receipt.")
         .supportedFamilies([.systemSmall,.accessoryCircular,.accessoryRectangular])
    }
}
struct QuickView:View {
    @Environment(\.widgetFamily) var family
    var body:some View {
        Group {
            if family == .accessoryCircular { Image(systemName:"divide.circle.fill").font(.title) }
            else if family == .accessoryRectangular { Label("Split a bill",systemImage:"divide.circle.fill").font(.headline) }
            else {
                VStack(alignment:.leading,spacing:12) {
                    Text(TallyfoxBrand.shortName).font(.headline)
                    Link(destination:URL(string:"calicosplit://split")!) { Label("Split a bill",systemImage:"divide.circle") }
                    Link(destination:URL(string:"calicosplit://dinner")!) { Label("Itemize",systemImage:"receipt") }
                }.font(.subheadline.bold())
            }
        }.widgetURL(URL(string:"calicosplit://split"))
    }
}
struct DinnerActivity:Widget {
    var body:some WidgetConfiguration {
        ActivityConfiguration(for:DinnerAttributes.self) { context in
            HStack {
                Image(systemName:"fork.knife.circle.fill").font(.largeTitle).foregroundStyle(TallyfoxOrange.link)
                VStack(alignment:.leading) {
                    Text("Tallyfox · Dinner").font(.headline)
                    Text(context.state.remaining == 0 ? "All items claimed" : "\(context.state.remaining) of \(context.state.total) items unclaimed")
                }
            }.padding().frame(maxWidth:.infinity,alignment:.leading)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("Dinner",systemImage:"fork.knife") }
                DynamicIslandExpandedRegion(.trailing) { Text("\(context.state.total-context.state.remaining)/\(context.state.total)") }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(value:Double(context.state.total-context.state.remaining),total:Double(max(context.state.total,1)))
                        .tint(TallyfoxOrange.fill)
                }
            } compactLeading: { Image(systemName:"fork.knife") }
            compactTrailing: { Text("\(context.state.remaining) left") }
            minimal: { Text("\(context.state.remaining)") }
        }
    }
}
