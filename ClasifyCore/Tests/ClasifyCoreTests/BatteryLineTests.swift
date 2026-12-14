import Testing
@testable import ClasifyCore

/// CLA-226: the iPhone's battery play log line.
@Suite struct BatteryLineTests {
    @Test func aLineHasEveryValue() {
        #expect(BatteryLine.line(level: 0.65, charging: false, onPower: false, app: "active", brightness: 0.4213,
                                 lowPower: false, playing: true, why: "5 min")
            == "battery 65 %, not charging, app active, brightness 0.42, low power no, playing yes, why 5 min")
    }

    @Test func chargingFullAndNoReading() {
        #expect(BatteryLine.line(level: 0.8, charging: true, onPower: true, app: "background", brightness: 0.4,
                                 lowPower: true, playing: false, why: "charge")
            == "battery 80 %, charging, app background, brightness 0.40, low power yes, playing no, why charge")
        #expect(BatteryLine.line(level: 1, charging: false, onPower: true, app: "inactive", brightness: 1,
                                 lowPower: false, playing: false, why: "app inactive")
            == "battery 100 %, full on power, app inactive, brightness 1.00, low power no, playing no, why app inactive")
        #expect(BatteryLine.line(level: nil, charging: false, onPower: false, app: "active", brightness: 0.05,
                                 lowPower: false, playing: false, why: "start")
            == "battery - %, not charging, app active, brightness 0.05, low power no, playing no, why start")
        #expect(BatteryLine.line(level: 0.5, charging: false, onPower: false, app: "background", brightness: nil,
                                 lowPower: false, playing: true, why: "5 min")
            == "battery 50 %, not charging, app background, brightness -, low power no, playing yes, why 5 min")
    }

    @Test func aTimedLineIsDueAfterFiveMinutes() {
        #expect(!BatteryLine.due(now: 1000, last: nil))
        #expect(!BatteryLine.due(now: 1299, last: 1000))
        #expect(BatteryLine.due(now: 1300, last: 1000))
    }
}
