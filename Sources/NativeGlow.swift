import SwiftUI

struct NativeGlow: View {
    @EnvironmentObject var viewer: ViewerController
    @StateObject private var storyboard = Storyboard()
    @State private var frame: UIImage?
    @State private var token = 0
    @State private var shown = -1
    @State private var misses = 0
    @State private var loggedFor = ""

    private func loadStoryboard() {
        shown = -1
        misses = 0
        if let d = viewer.details, d.videoID == viewer.current?.videoID {
            storyboard.load(spec: d.storyboard, videoID: d.videoID, duration: viewer.duration)
        } else {
            storyboard.reset()
            frame = nil
        }
    }

    private func refresh() {
        guard let i = storyboard.cellIndex(at: viewer.position), i != shown else { return }
        guard let f = storyboard.frame(at: viewer.position) else {
            misses += 1
            if misses == 8 { Log.add("glow frames: no preview frame after 8 tries") }
            return
        }
        misses = 0
        shown = i
        if let id = viewer.current?.videoID, id != loggedFor {
            loggedFor = id
            Log.add("glow frames: first frame \(Int(f.size.width))x\(Int(f.size.height))")
        }
        withAnimation(.easeInOut(duration: 1.5)) {
            frame = f
            token += 1
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let frame {
                    let a = frame.size.width / max(frame.size.height, 1)
                    let w = min(geo.size.width, geo.size.height * a)
                    let h = w / a
                    Image(uiImage: frame)
                        .resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 40, opaque: true)
                        .mask {
                            Rectangle()
                                .overlay { Rectangle().frame(width: w, height: h).blendMode(.destinationOut) }
                                .compositingGroup()
                        }
                        .id(token)
                        .transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear { loadStoryboard() }
        .onChange(of: viewer.details?.storyboard) { _ in loadStoryboard() }
        .onChange(of: viewer.current?.videoID) { _ in loadStoryboard() }
        .onReceive(storyboard.$version) { _ in refresh() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in refresh() }
    }
}
