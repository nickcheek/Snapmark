import AppKit
import CryptoKit

final class Updater {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String
    private static let repository = "nickcheek/Snapmark"
    private var busy = false
    private var manual = false
    private var deferredVersion: String?

    func start() {
        check()
        Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in self?.check() }
    }

    func check(manually: Bool = false) {
        manual = manual || manually
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false; manual = false }
            do {
                guard let version = try await Self.latest() else {
                    if manual { message("Snapmark is up to date", "You’re running version \(Self.version).") }
                    return
                }
                guard manual || version != deferredVersion else { return }
                let file = try await Self.download(version)
                defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
                let alert = NSAlert()
                alert.messageText = "Snapmark \(version) is ready"
                alert.informativeText = "You have \(Self.version). Install the update and reopen Snapmark?"
                alert.addButton(withTitle: "Install and Restart")
                alert.addButton(withTitle: "Later")
                guard alert.runModal() == .alertFirstButtonReturn else {
                    deferredVersion = version
                    return
                }
                manual = true
                try await Self.install(file, version: version)
                NSApp.terminate(nil)
            } catch {
                if manual {
                    message("Couldn’t update Snapmark", error.localizedDescription + "\n\nYou can download the latest version from github.com/nickcheek/Snapmark/releases.")
                }
            }
        }
    }

    private func message(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }

    private struct Release: Decodable { let tag_name: String }

    static func newerVersion(_ tag: String, than current: String) throws -> String? {
        guard tag.range(of: #"^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z"#, options: .regularExpression) != nil else {
            throw URLError(.cannotParseResponse)
        }
        let candidate = String(tag.dropFirst())
        return candidate.compare(current, options: .numeric) == .orderedDescending ? candidate : nil
    }

    private static func fetch(_ address: String) async throws -> Data {
        var request = URLRequest(url: URL(string: address)!, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("Snapmark/\(version)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    private static func latest() async throws -> String? {
        let data = try await fetch("https://api.github.com/repos/\(repository)/releases/latest")
        let release = try JSONDecoder().decode(Release.self, from: data)
        return try newerVersion(release.tag_name, than: version)
    }

    private static func download(_ version: String) async throws -> URL {
        let name = "Snapmark-\(version).dmg"
        let address = "https://github.com/\(repository)/releases/download/v\(version)/\(name)"
        let checksum = try await fetch(address + ".sha256")
        let image = try await fetch(address)
        let digest = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        guard String(decoding: checksum, as: UTF8.self).split(separator: " ").first == Substring(digest) else {
            throw Failure("The download failed its checksum check.")
        }
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        let file = folder.appendingPathComponent(name)
        do {
            try image.write(to: file)
            try verify(file, app: false)
            return file
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
    }

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static func run(_ executable: String, _ arguments: [String], _ failure: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(failure) }
    }

    private static func verify(_ url: URL, app: Bool) throws {
        var requirement = #"anchor apple generic and certificate leaf[subject.OU] = "MP2BU74JC2""#
        if app { requirement += #" and identifier "local.nicholascheek.snapmark""# }
        try run("/usr/bin/codesign", ["--verify", "--strict", "-R=" + requirement, url.path],
                "The update’s developer signature didn’t match.")
        let options = app ? ["execute"] : ["open", "--context", "context:primary-signature"]
        try run("/usr/sbin/spctl", ["--assess", "--type"] + options + [url.path], "macOS couldn’t verify this update.")
    }

    private static func install(_ file: URL, version: String) async throws {
        let fm = FileManager.default
        let current = Bundle.main.bundleURL
        let mount = file.deletingLastPathComponent().appendingPathComponent("mount")
        try fm.createDirectory(at: mount, withIntermediateDirectories: false)
        try run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path, file.path],
                "Couldn’t open the update.")
        defer { try? run("/usr/bin/hdiutil", ["detach", "-force", mount.path], "Couldn’t eject the update.") }
        let stage = current.deletingLastPathComponent().appendingPathComponent(".Snapmark-\(UUID().uuidString).app")
        try fm.copyItem(at: mount.appendingPathComponent("Snapmark.app"), to: stage)
        defer { try? fm.removeItem(at: stage) }
        guard try stage.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]).isDirectory == true,
              try stage.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else {
            throw Failure("Invalid app bundle.")
        }
        try verify(stage, app: true)
        guard Bundle(url: stage)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version else {
            throw Failure("The app version doesn’t match the release.")
        }
        guard renamex_np(stage.path, current.path, UInt32(RENAME_SWAP)) == 0 else {
            throw Failure("Move Snapmark to Applications and try again.")
        }
        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
        launcher.arguments = ["-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open "$2""#,
                              "snapmark", String(getpid()), current.path]
        do { try launcher.run() }
        catch {
            renamex_np(stage.path, current.path, UInt32(RENAME_SWAP))
            throw error
        }
    }
}
