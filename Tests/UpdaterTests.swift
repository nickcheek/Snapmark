@main
struct UpdaterTests {
    static func main() throws {
        let newer = try Updater.newerVersion("v1.10.0", than: "1.9.9")
        let same = try Updater.newerVersion("v1.0.0", than: "1.0.0")
        let older = try Updater.newerVersion("v1.0.0", than: "2.0.0")
        precondition(newer == "1.10.0" && same == nil && older == nil)
        do {
            _ = try Updater.newerVersion("v2.0.0-beta", than: "1.0.0")
            preconditionFailure("Prerelease accepted")
        } catch {}
    }
}
