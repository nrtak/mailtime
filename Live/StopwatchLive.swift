import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private let coral = Color(red:1,green:0.54,blue:0.35)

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
            }.tint(coral).foregroundStyle(.black)
            if !state.stopwatch || state.running {
                Button(intent:SessionControl(id,state.stopwatch ? "lap":"minute")) {
                    Text(state.stopwatch ? "Lap":"+1 min").frame(minWidth:64,minHeight:32)
                }.tint(.white.opacity(0.18)).foregroundStyle(.white)
            }
        }.buttonStyle(.borderedProminent).font(.subheadline.bold())
    }
}

@main struct StopwatchLive:Widget {
    var body:some WidgetConfiguration {
        ActivityConfiguration(for:RunAttributes.self) { context in
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Image(systemName:context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(coral)
                    Text(context.state.name).font(.headline).lineLimit(1)
                    Spacer()
                    Text(context.isStale ? "Finished":context.state.running ? context.state.detail:"Paused").font(.caption)
                }
                LiveTime(state:context.state,stale:context.isStale).font(.largeTitle)
                if !context.isStale { LiveButtons(id:context.attributes.sessionID,state:context.state) }
            }.padding(16).foregroundStyle(.white)
            .activityBackgroundTint(Color(red:0.12,green:0.19,blue:0.17))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.name).lineLimit(1).font(.headline).foregroundStyle(coral)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveTime(state:context.state,stale:context.isStale).font(.title2).frame(width:114)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale { Text("Finished") }
                    else { LiveButtons(id:context.attributes.sessionID,state:context.state) }
                }
            } compactLeading: {
                Image(systemName:context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(coral)
            } compactTrailing: {
                LiveTime(state:context.state,stale:context.isStale).frame(width:64)
            } minimal: {
                Image(systemName:context.isStale ? "checkmark.circle":context.state.stopwatch ? "stopwatch":"timer").foregroundStyle(coral)
            }.keylineTint(coral)
        }
    }
}
