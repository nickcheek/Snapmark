@main
struct ScreenTextTests {
    static func main() {
        precondition(ScreenText.plainText([]) == nil)
        precondition(ScreenText.plainText([" ", "\t"]) == nil)
        precondition(ScreenText.plainText(["First line", "Second line"]) == "First line\nSecond line")
    }
}
