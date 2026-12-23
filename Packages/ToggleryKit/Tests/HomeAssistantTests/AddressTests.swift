import Testing
@testable import HomeAssistant

struct AddressTests {
    @Test(arguments: [
        ("homeassistant.local:8123", "http://homeassistant.local:8123"),
        ("  http://192.168.1.10:8123/lovelace/0?x=1 \n", "http://192.168.1.10:8123"),
        ("https://Home.Example.com/", "https://home.example.com"),
        // Never plain HTTP on the internet unless the user typed it.
        ("home.example.com", "https://home.example.com"),
        ("wss://home.example.com/api/websocket", "https://home.example.com"),
        ("https://user:secret@home.example.com", "https://home.example.com"),
        ("http://[fd00::1]:8123", "http://[fd00::1]:8123"),
    ])
    func acceptsWhatPeopleType(text: String, expected: String) {
        #expect(HomeAssistantAddress(text)?.url.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "http://", "ftp://home.local", "file:///etc", "my house"])
    func rejectsTheRest(text: String) { #expect(HomeAssistantAddress(text) == nil) }

    @Test func webSocketAddress() {
        #expect(HomeAssistantAddress("home.local:8123")?.webSocketURL.absoluteString == "ws://home.local:8123/api/websocket")
        #expect(HomeAssistantAddress("https://a.example")?.webSocketURL.absoluteString == "wss://a.example/api/websocket")
    }

    @Test(arguments: [
        ("http://home.example.com", true), ("http://8.8.8.8:8123", true), ("http://172.32.0.1", true), ("http://[2001:db8::1]", true),
        ("http://10.example.com", true),
        ("https://home.example.com", false), ("http://homeassistant.local", false), ("http://homeassistant:8123", false),
        ("http://172.20.0.1", false), ("http://127.0.0.1", false), ("http://100.100.1.1", false), ("http://[fe80::1]", false),
    ])
    func warnsAboutPlainHTTPOutsideOfHome(text: String, exposed: Bool) {
        #expect(HomeAssistantAddress(text)?.isExposed == exposed)
    }
}
