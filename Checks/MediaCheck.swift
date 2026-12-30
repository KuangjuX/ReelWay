import Foundation

// Run with check-apple.sh on a Mac. Uses an isolated temporary directory.
@main
struct MediaCheck {
    static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = URL(fileURLWithPath: CommandLine.arguments[1])
        let copy = root.appendingPathComponent("copy.mp4")
        let still = root.appendingPathComponent("frame.jpg")
        let digest = try Disk.digest(source, copyTo: copy, progress: { _ in })
        let second = try Disk.digest(copy, progress: { _ in })
        guard digest == second, Disk.size(copy) == Disk.size(source) else {
            throw Problem("本机副本不一致")
        }
        let report = try await Disk.inspect(copy, poster: still)
        guard abs(report.duration - 24) < 0.05, !report.audio, Disk.size(still) > 100 else {
            throw Problem("短片轨道、时长或缩略图不符")
        }
        var film = Film(id: UUID().uuidString, title: "测试样片", ext: "mp4", bytes: Disk.size(copy),
                        digest: digest, duration: report.duration, audio: report.audio)
        film.position = 9.25
        film.trip = true
        try film.save(in: root)
        let saved = try Disk.read(Film.self, at: root.appendingPathComponent("info.json"))
        guard saved.position == 9.25, saved.trip else { throw Problem("进度未持久化") }
        let invalid = root.appendingPathComponent("bad.mp4")
        try Data("<html>Sign in</html>".utf8).write(to: invalid)
        var rejected = false
        do { _ = try Disk.digest(invalid, progress: { _ in }) }
        catch { rejected = true }
        guard rejected else { throw Problem("网页被误识别为影片") }
        let bytes = try Data(contentsOf: source)
        try Data(bytes.prefix(96)).write(to: invalid)
        rejected = false
        do { _ = try await Disk.inspect(invalid) }
        catch { rejected = true }
        guard rejected else { throw Problem("截断视频被误识别为完整影片") }
        print("通过：流式复制、内容摘要、抽帧、无声轨道、进度存取、网页与截断文件检查。")
    }
}
