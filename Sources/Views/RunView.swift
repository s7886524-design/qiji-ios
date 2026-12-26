import SwiftUI
import CoreLocation

struct RunView: View {
    @ObservedObject var recorder: RunRecorder

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 21) {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("ACTIVITY / TRACKING")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .tracking(1.5)
                                .foregroundStyle(QijiDesign.blue)
                            Text("跑单记录")
                                .font(.system(size: 29, weight: .bold, design: .rounded))
                                .foregroundStyle(QijiDesign.ink)
                            Text("记录每一次配送轨迹与里程")
                                .font(.system(size: 13))
                                .foregroundStyle(QijiDesign.secondaryInk)
                        }
                        Spacer()
                        Text(recorder.isRecording ? "正在记录" : "本机记录")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(recorder.isRecording ? QijiDesign.blue : QijiDesign.secondaryInk)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(.white, in: Capsule())
                    }

                    heroCard

                    VStack(alignment: .leading, spacing: 13) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("本次数据")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(QijiDesign.ink)
                            Spacer()
                            Text(recorder.isRecording ? "实时更新" : "等待开始")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(QijiDesign.secondaryInk)
                        }
                        HStack(spacing: 12) {
                            primaryMetric(value: formatDistance(recorder.distanceMeters), title: "累计里程", symbol: "point.topleft.down.curvedto.point.bottomright.up")
                            primaryMetric(value: formatDuration(recorder.elapsedSeconds), title: "记录时长", symbol: "clock")
                        }
                        HStack(spacing: 9) {
                            Image(systemName: "point.3.connected.trianglepath.dotted")
                                .foregroundStyle(QijiDesign.blue)
                            Text("已记录轨迹点")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(QijiDesign.secondaryInk)
                            Spacer()
                            Text("\(recorder.points.count)")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(QijiDesign.ink)
                                .contentTransition(.numericText())
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 11)
                        .background(QijiDesign.canvas, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(15)
                    .background(.white, in: RoundedRectangle(cornerRadius: 21, style: .continuous))

                    Button {
                        withAnimation(QijiDesign.spring()) {
                            recorder.isRecording ? recorder.stop() : recorder.start()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: recorder.isRecording ? "stop.fill" : "record.circle")
                                .font(.system(size: 17, weight: .semibold))
                            Text(recorder.isRecording ? "结束跑单并保存" : "开始跑单")
                                .font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .frame(height: 58)
                        .background(recorder.isRecording ? QijiDesign.coral : QijiDesign.blue, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(QijiPressStyle(pressedScale: 0.975))

                    if let error = recorder.lastError {
                        Text(error)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(QijiDesign.coral)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    historyCard

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(QijiDesign.secondaryInk)
                        Text("跑单轨迹仅保存在本机，不会自动上传。请在 iPhone 设置中允许骑迹使用“始终”定位，才能在后台持续记录。")
                            .font(.system(size: 10))
                            .foregroundStyle(QijiDesign.secondaryInk)
                    }
                    .padding(.horizontal, 3)
                }
                .padding(.horizontal, 17)
                .padding(.top, 20)
                .padding(.bottom, 28)
            }
            .background(QijiDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(QijiDesign.blue)
    }

    private func primaryMetric(value: String, title: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(QijiDesign.blue)
            Text(value)
                .font(.system(size: 23, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(QijiDesign.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(QijiDesign.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(QijiDesign.canvas, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(QijiDesign.spring(0.35, 0.82), value: value)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TODAY · DELIVERY")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.62))
                    Text(recorder.isRecording ? "正在记录本次跑单" : "准备开始跑单")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                    Text(recorder.isRecording ? "轨迹正在本机持续保存" : "开始后自动记录配送轨迹")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                ZStack {
                    Circle().fill(.white.opacity(0.10)).frame(width: 62, height: 62)
                    Circle().stroke(.white.opacity(0.16), lineWidth: 1).frame(width: 62, height: 62)
                    Image(systemName: recorder.isRecording ? "location.fill" : "location")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(recorder.isRecording ? QijiDesign.sky : .white)
                        .contentTransition(.symbolEffect(.replace))
                }
                .scaleEffect(recorder.isRecording ? 1.04 : 1)
                .animation(QijiDesign.spring(0.45, 0.72), value: recorder.isRecording)
            }
            HStack(spacing: 7) {
                Circle()
                    .fill(recorder.isRecording ? QijiDesign.sky : .white.opacity(0.45))
                    .frame(width: 7, height: 7)
                Text(recorder.isRecording ? "GPS 记录中" : "等待开始")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.82))
                Spacer()
                Text(recorder.isRecording ? "LIVE" : "READY")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(21)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(QijiDesign.ink)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(QijiDesign.blue.opacity(0.45))
                        .frame(width: 150, height: 150)
                        .blur(radius: 38)
                        .offset(x: 38, y: 55)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: QijiDesign.ink.opacity(0.16), radius: 20, x: 0, y: 9)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("历史跑单")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Text("最近保存的配送轨迹")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
                Spacer()
                Text("\(recorder.savedTrackCount) 段")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(QijiDesign.blue)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(QijiDesign.blue.opacity(0.08), in: Capsule())
            }

            if recorder.savedTracks.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                        .font(.system(size: 18))
                        .foregroundStyle(QijiDesign.secondaryInk)
                    Text("结束第一次跑单后，轨迹会保存在这里。")
                        .font(.system(size: 12))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
                .padding(.vertical, 8)
            } else {
                ForEach(Array(recorder.savedTracks.suffix(5).reversed().enumerated()), id: \.offset) { item in
                    let track = item.element
                    if let first = track.first, let last = track.last {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(QijiDesign.blue.opacity(0.10))
                                .frame(width: 38, height: 38)
                                .overlay {
                                    Image(systemName: "bicycle")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(QijiDesign.blue)
                                }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(last.timestamp.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(QijiDesign.ink)
                                Text("\(track.count) 个轨迹点 · \(formatDuration(last.timestamp.timeIntervalSince(first.timestamp)))")
                                    .font(.system(size: 11))
                                    .foregroundStyle(QijiDesign.secondaryInk)
                            }
                            Spacer()
                            Text(formatDistance(trackDistance(track)))
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(QijiDesign.ink)
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
        }
        .padding(18)
        .qijiCard()
    }

    private var metricDivider: some View {
        Rectangle()
            .fill(QijiDesign.ink.opacity(0.08))
            .frame(width: 1, height: 42)
    }

    private func metric(value: String, title: String, symbol: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(QijiDesign.blue)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(QijiDesign.ink)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(QijiDesign.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .animation(QijiDesign.spring(0.35, 0.82), value: value)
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
