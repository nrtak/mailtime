import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private let calicoSky = Color(red:130/255,green:209/255,blue:1)
private let calicoButtonInk = Color(red:18/255,green:41/255,blue:58/255)
private let calicoCharcoal = Color(red:48/255,green:46/255,blue:43/255)

private struct CalicoControl: ButtonStyle {
    @Environment(\.widgetRenderingMode) private var mode
    var primary = false
    var compact = false
    var accessory = false

    func makeBody(configuration:Configuration) -> some View {
        let systemTint = accessory || mode != .fullColor
        let shape = RoundedRectangle(cornerRadius:compact ? 12:16,style:.continuous)
        let fill = primary ? calicoSky : Color(white:0.28)
        configuration.label
            .font(compact ? .subheadline.bold():.headline)
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(systemTint ? Color.primary:(primary ? calicoButtonInk:Color.white))
            .frame(minHeight:compact ? 36:44)
            .background(systemTint ? Color.primary.opacity(0.14):fill,in:shape)
            .overlay(shape.strokeBorder(systemTint ? Color.primary.opacity(0.35) :
                (primary ? calicoSky:Color.white.opacity(0.28)),lineWidth:1))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.85:1)
    }
}

private struct LiveTime:View {
    let state:RunAttributes.ContentState
    let stale:Bool
    var body:some View {
        Group {
            if stale { Text("00:00") }
            else if state.running && state.start < state.end {
                Text(timerInterval:state.start...state.end,countsDown:!state.stopwatch)
            } else { Text(state.fixed) }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
    }
}

private struct LiveButtons: View {
    let id: UUID
    let state: RunAttributes.ContentState
    var body:some View {
        HStack(spacing:10) {
            Button(intent:SessionControl(id,state.running ? "pause":"resume")) {
                Label(state.running ? "Pause":"Resume",systemImage:state.running ? "pause.fill":"play.fill")
                    .frame(maxWidth:.infinity,minHeight:32)
            }.buttonStyle(CalicoControl(primary:true))
            if !state.stopwatch || state.running {
                Button(intent:SessionControl(id,state.stopwatch ? "lap":"minute")) {
                    Text(state.stopwatch ? "Lap":"+1 min").frame(minWidth:92)
                }.buttonStyle(CalicoControl())
                    .accessibilityLabel(state.stopwatch ? "Record lap":"Add one minute")
            }
        }
    }
}

@main struct PlusWidgets:WidgetBundle {
    var body:some Widget {
        StopwatchLive()
        QuickWidget()
        LockStart()
    }
}
struct StopwatchLive:Widget {
    var body:some WidgetConfiguration {
        ActivityConfiguration(for:RunAttributes.self) { context in
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Image(systemName:context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(calicoSky)
                    Text(context.state.name).font(.headline).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength:4)
                    Text(context.isStale ? "Finished":context.state.running ? context.state.detail:"Paused")
                        .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
                }
                LiveTime(state:context.state,stale:context.isStale).font(.largeTitle.weight(.medium))
                if !context.isStale { LiveButtons(id:context.attributes.sessionID,state:context.state) }
            }.padding(16).foregroundStyle(.white)
            .activityBackgroundTint(calicoCharcoal)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.name).lineLimit(1).minimumScaleFactor(0.85).font(.headline).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveTime(state:context.state,stale:context.isStale).font(.title2.weight(.medium)).frame(width:114,alignment:.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale { Text("Finished") }
                    else { LiveButtons(id:context.attributes.sessionID,state:context.state) }
                }
            } compactLeading: {
                Image(systemName:context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(calicoSky)
            } compactTrailing: {
                LiveTime(state:context.state,stale:context.isStale).font(.subheadline.bold()).frame(width:64,alignment:.trailing)
            } minimal: {
                Image(systemName:context.isStale ? "checkmark.circle":context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(calicoSky)
            }.keylineTint(calicoSky)
        }
    }
}


private struct QuickEntry:TimelineEntry { let date = Date() }
private struct QuickProvider:TimelineProvider {
    func placeholder(in context:Context) -> QuickEntry { QuickEntry() }
    func getSnapshot(in context:Context,completion:@escaping (QuickEntry)->Void) { completion(QuickEntry()) }
    func getTimeline(in context:Context,completion:@escaping (Timeline<QuickEntry>)->Void) {
        completion(Timeline(entries:[QuickEntry()],policy:.never))
    }
}
struct QuickWidget:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"StopwatchPlusQuickStart",provider:QuickProvider()) { _ in
            VStack(spacing:6) {
                Label("Quick start",systemImage:"bolt.fill").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
                Button(intent:QuickRun(0)) {
                    Label("Stopwatch",systemImage:"stopwatch").frame(maxWidth:.infinity)
                }
                    .buttonStyle(CalicoControl(primary:true,compact:true))
                    .accessibilityLabel("Start stopwatch")
                HStack(spacing:6) {
                    ForEach([5,15],id:\.self) { n in
                        Button(intent:QuickRun(n)) { Text("\(n)m").monospacedDigit().frame(maxWidth:.infinity) }
                            .buttonStyle(CalicoControl(compact:true))
                            .accessibilityLabel("Start \(n) minute timer")
                    }
                }
            }.containerBackground(for:.widget) { calicoCharcoal }
                .foregroundStyle(.white)
        }.configurationDisplayName("Quick start").description("Start a stopwatch or timer.").supportedFamilies([.systemSmall])
    }
}

struct LockStart:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"CalicoLockStart",provider:QuickProvider()) { _ in
            LockButtons().containerBackground(.clear,for:.widget)
        }.configurationDisplayName("Quick timer").description("Start a timer from the Lock Screen.")
            .supportedFamilies([.accessoryCircular,.accessoryRectangular])
    }
}
private struct LockButtons:View {
    @Environment(\.widgetFamily) private var family
    var body:some View {
        if family == .accessoryCircular {
            Button(intent:QuickRun(5)) {
                ZStack { AccessoryWidgetBackground(); Text("5m").font(.headline) }
            }.buttonStyle(.plain).accessibilityLabel("Start five minutes")
        } else {
            HStack(spacing:6) {
                ForEach([1,5,15],id:\.self) { n in
                    Button(intent:QuickRun(n)) { Text("\(n)m").monospacedDigit().frame(maxWidth:.infinity,minHeight:40) }
                        .buttonStyle(CalicoControl(compact:true,accessory:true))
                        .accessibilityLabel("Start \(n) minute timer")
                }
            }
        }
    }
}


