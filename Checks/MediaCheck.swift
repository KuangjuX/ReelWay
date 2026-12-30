import Foundation
import Darwin

// Run with check-apple.sh on a Mac. Uses an isolated temporary directory.
@main
struct MediaCheck {
    // Sparse padding exercises long synchronous reads without checking a large media fixture into Git.
    static func checkReadMemory(in root: URL) throws {
        let file = root.appendingPathComponent("sparse.mp4")
        try Data("0000ftyp".utf8).write(to: file)
        let handle = try FileHandle(forWritingTo: file)
        let mib = 1024 * 1024
        try handle.truncate(atOffset: UInt64(192 * mib))
        try handle.close()
        func peakBytes() throws -> Int {
            var usage = rusage()
            guard getrusage(RUSAGE_SELF, &usage) == 0 else { throw Problem("无法读取内存使用量。") }
            return Int(usage.ru_maxrss)
        }
        let initial = try peakBytes()
        _ = try Disk.digest(file) { _ in }
        let growth = try peakBytes() - initial
        guard growth < 96 * mib else { throw Problem("分块校验期间内存异常增长。") }
        print("192 MiB 测试文件校验期间峰值内存增加 \(growth / mib) MiB。")
    }

    static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try checkReadMemory(in: root)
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
