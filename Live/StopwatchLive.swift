import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private let calicoTurquoise = Color(red:8/255,green:191/255,blue:188/255)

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
            }.tint(calicoTurquoise).foregroundStyle(.black)
            if !state.stopwatch || state.running {
                Button(intent:SessionControl(id,state.stopwatch ? "lap":"minute")) {
                    Text(state.stopwatch ? "Lap":"+1 min").frame(minWidth:64,minHeight:32)
                }.tint(.white.opacity(0.18)).foregroundStyle(.white)
            }
        }.buttonStyle(.borderedProminent).font(.subheadline.bold())
    }
}

@main struct PlusWidgets:WidgetBundle {
    var body:some Widget {
        StopwatchLive()
        QuickWidget()
    }
}
struct StopwatchLive:Widget {
    var body:some WidgetConfiguration {
        ActivityConfiguration(for:RunAttributes.self) { context in
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Image(systemName:context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(calicoTurquoise)
                    Text(context.state.name).font(.headline).lineLimit(1)
                    Spacer()
                    Text(context.isStale ? "Finished":context.state.running ? context.state.detail:"Paused").font(.caption)
                }
                LiveTime(state:context.state,stale:context.isStale).font(.largeTitle)
                if !context.isStale { LiveButtons(id:context.attributes.sessionID,state:context.state) }
            }.padding(16).foregroundStyle(.white)
            .activityBackgroundTint(Color(red:48/255,green:46/255,blue:43/255))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.name).lineLimit(1).font(.headline).foregroundStyle(calicoTurquoise)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveTime(state:context.state,stale:context.isStale).font(.title2).frame(width:114)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale { Text("Finished") }
                    else { LiveButtons(id:context.attributes.sessionID,state:context.state) }
                }
            } compactLeading: {
                Image(systemName:context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(calicoTurquoise)
            } compactTrailing: {
                LiveTime(state:context.state,stale:context.isStale).frame(width:64)
            } minimal: {
                Image(systemName:context.isStale ? "checkmark.circle":context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(calicoTurquoise)
            }.keylineTint(calicoTurquoise)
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
            VStack(spacing:8) {
                Label("Quick start",systemImage:"bolt.fill").font(.caption.bold())
                Button(intent:QuickRun(0)) { Label("Start",systemImage:"stopwatch").frame(maxWidth:.infinity) }
                    .buttonStyle(.borderedProminent).tint(calicoTurquoise).foregroundStyle(.black)
                HStack {
                    ForEach([5,15],id:\.self) { n in
                        Button(intent:QuickRun(n)) { Text("\(n)m").bold() }
                    }
                }.buttonStyle(.bordered)
            }.containerBackground(for:.widget) { Color(red:48/255,green:46/255,blue:43/255) }.foregroundStyle(.white)
        }.configurationDisplayName("Quick start").description("Start a stopwatch or timer.").supportedFamilies([.systemSmall])
    }
}
