import Foundation
import Testing

@testable import bg_location_core

struct WireTests {
  @Test func aDartNullStaysANullSoItCanResetAKey() {
    let settings = Wire.settings(["method": nil, "url": NSNull(), "persist": true])
    #expect(settings.count == 3)
    #expect(settings["method"] is NSNull)
    #expect(settings["url"] is NSNull)
    #expect(settings["persist"] as? Bool == true)
  }

  @Test func eventsKeepTheirValues() throws {
    let record: [String: Any] = [
      "uuid": "u1", "latitude": 1.5, "longitude": 2.5, "accuracy": 8.0, "timestamp": Int64(1_700_000_000_123),
      "motionState": "IN_VEHICLE", "odometer": 12.5,
    ]
    let location = try #require(Wire.event(["type": "location", "record": record]) as? LocationEvent)
    #expect(location.record.uuid == "u1")
    #expect(location.record.timestamp == 1_700_000_000_123)
    #expect(location.record.motionState == "IN_VEHICLE")
    #expect(location.record.speed == -1)  // missing = unknown

    let sync = try #require(
      Wire.event(["type": "sync", "status": 503, "retryable": true, "count": 2, "body": "busy"]) as? SyncEvent)
    #expect(sync.status == 503)
    #expect(sync.retryable)
    #expect(sync.count == 2)
  }

  @Test func whatItCannotReadIsDropped() {
    #expect(Wire.event(["type": "location", "record": ["latitude": 1.0]]) == nil)
    #expect(Wire.event(["type": "somethingNew"]) == nil)
  }
}
