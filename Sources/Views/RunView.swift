import SwiftUI
import CoreLocation

struct RunView: View {
    @StateObject private var recorder = RunRecorder()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 12) {
                        Image(systemName: recorder.isRecording ? "location.fill" : "location")
                            .font(.system(size: 38, weight: .light))
                            .foregroundStyle(recorder.isRecording ? .green : .secondary)
                            .frame(width: 82, height: 82)
                            .background(.white, in: Circle())

                        Text(recorder.isRecording ? "正在记录本次跑单" : "准备开始跑单")
                            .font(.system(size: 21, weight: .bold))
                        Text(recorder.isRecording
                             ? "后台定位已开启，轨迹会持续保存在本机"
                             : "开始后记录配送轨迹，结束时自动保存")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .background(.white, in: RoundedRectangle(cornerRadius: 20))

                    HStack(spacing: 0) {
                        metric(value: formatDistance(recorder.distanceMeters), title: "本次里程")
                        Divider().frame(height: 44)
                        metric(value: formatDuration(recorder.elapsedSeconds), title: "记录时长")
                        Divider().frame(height: 44)
                        metric(value: "\(recorder.points.count)", title: "轨迹点")
                    }
                    .padding(.vertical, 18)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))

                    Button {
                        recorder.isRecording ? recorder.stop() : recorder.start()
                    } label: {
                        Text(recorder.isRecording ? "结束跑单并保存" : "开始跑单")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(recorder.isRecording ? Color.red : Color(red: 0.86, green: 0.12, blue: 0.16), in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    if let error = recorder.lastError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("历史跑单")
                                .font(.system(size: 16, weight: .bold))
                            Spacer()
                            Text("\(recorder.savedTrackCount) 段")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        if recorder.savedTracks.isEmpty {
                            Text("结束第一次跑单后，轨迹会保存在这里。")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            ForEach(Array(recorder.savedTracks.suffix(5).reversed().enumerated()), id: \.offset) { item in
                                let track = item.element
                                if let first = track.first, let last = track.last {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(last.timestamp.formatted(date: .abbreviated, time: .shortened))
                                                .font(.system(size: 13, weight: .semibold))
                                            Text("\(track.count) 个轨迹点 · \(formatDuration(last.timestamp.timeIntervalSince(first.timestamp)))")
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(formatDistance(trackDistance(track)))
                                            .font(.system(size: 14, weight: .bold, design: .rounded))
                                    }
                                    .padding(.vertical, 5)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))

                    Text("跑单轨迹仅保存在本机，不会自动上传。请在 iPhone 设置中允许骑迹使用“始终”定位，才能在后台持续记录。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            .background(Color(red: 0.96, green: 0.96, blue: 0.96))
            .navigationTitle("跑单记录")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func metric(value: String, title: String) -> some View {
        VStack(spacing: 5) {
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func formatDistance(_ meters: Double) -> String {
        meters >= 1_000 ? String(format: "%.2f km", meters / 1_000) : String(format: "%.0f m", meters)
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        return hours > 0 ? "\(hours)小时\(minutes)分" : "\(minutes)分钟"
    }

    private func trackDistance(_ track: [TrackPoint]) -> Double {
        guard track.count > 1 else { return 0 }
        return zip(track, track.dropFirst()).reduce(0) { total, pair in
            let from = CLLocation(latitude: pair.0.latitude, longitude: pair.0.longitude)
            let to = CLLocation(latitude: pair.1.latitude, longitude: pair.1.longitude)
            let distance = from.distance(from: to)
            return total + (distance.isFinite && distance < 250 ? distance : 0)
        }
    }
}
