import SwiftUI

struct RunView: View {
    @StateObject private var recorder = RunRecorder()

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: recorder.isRecording ? "location.fill" : "location")
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(recorder.isRecording ? .green : .secondary)
                Text(recorder.isRecording ? "正在记录本次跑单" : "尚未开始跑单")
                    .font(.title3.weight(.semibold))
                Text(recorder.isRecording ? "轨迹点：\(recorder.points.count)" : "开始后会记录 GPS 轨迹；结束时保存到本机。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    recorder.isRecording ? recorder.stop() : recorder.start()
                } label: {
                    Text(recorder.isRecording ? "结束跑单并保存" : "开始跑单")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(recorder.isRecording ? Color.red : Color.blue, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 28)
                if let error = recorder.lastError {
                    Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
                }
                Spacer()
            }
            .padding(.top, 48)
            .navigationTitle("跑单记录")
            .navigationBarTitleDisplayMode(.inline)
            .background(Color(red: 0.96, green: 0.96, blue: 0.96))
        }
    }
}
