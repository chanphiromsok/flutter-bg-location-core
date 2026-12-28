import BgLocationNative
import Flutter
import Foundation

/// Thin bridge from Dart to the native engine. It forwards calls and events and holds no tracking logic.
///
/// The engine is already running: the framework starts it at every launch, also the ones iOS makes in the background, before
/// Flutter exists. This class only attaches while a Flutter engine exists. With no Dart listener events are dropped and tracking
/// carries on natively.
public final class BgLocationPlugin: NSObject, FlutterPlugin {
  private let events = EventStream()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = BgLocationPlugin()
    BgLocationHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: plugin)
    StreamEventsStreamHandler.register(with: registrar.messenger(), streamHandler: plugin.events)
    registrar.publish(plugin)  // so that Flutter calls detachFromEngine
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    BgLocationHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
    events.onCancel(withArguments: nil)
  }
}

/// Hands the engine's events to Dart on the main thread, in order.
private final class EventStream: StreamEventsStreamHandler {
  private var sink: PigeonEventSink<BgEvent>?

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<BgEvent>) {
    self.sink = sink
    // Only now: the engine hands over the errors it kept as soon as it gets a handler.
    BGLEngine.shared.setEventHandler { [weak self] event in
      guard let event = Wire.event(event) else { return }
      // Never `sync`: the engine waits for this call, and the main thread may be waiting for the engine.
      DispatchQueue.main.async { self?.sink?.success(event) }
    }
  }

  override func onCancel(withArguments arguments: Any?) {
    // Detaching without a listener must not stop the events of another Flutter engine.
    guard sink != nil else { return }
    BGLEngine.shared.setEventHandler(nil)
    sink = nil
  }
}

extension BgLocationPlugin: BgLocationHostApi {
  private var engine: BGLEngine { BGLEngine.shared }

  /// Dart gets the engine's own message, as on Android.
  private func forward<T>(_ work: () throws -> T) throws -> T {
    do { return try work() } catch {
      throw PigeonError(code: "BgLocationError", message: error.localizedDescription, details: nil)
    }
  }

  func configure(config: [String: Any?]?) throws {
    try forward { try engine.configure(config.map(Wire.settings)) }
  }

  func start() throws { try forward { try engine.start() } }

  func stop() throws { try forward { try engine.stop() } }

  func isEnabled() throws -> Bool { engine.isEnabled }

  func getState() throws -> String { engine.state }

  func setConfig(partial: [String: Any?]) throws {
    try forward { try engine.setConfig(Wire.settings(partial)) }
  }

  func resetConfig() throws { try forward { try engine.resetConfig() } }

  func getConfig() throws -> [String: Any?] { engine.config() }

  func setAuthTokens(accessToken: String?, refreshToken: String?) throws {
    try forward { try engine.setAuthTokensWithAccessToken(accessToken, refreshToken: refreshToken) }
  }

  func sync() throws { try forward { try engine.sync() } }

  func retryFailedUploads() throws -> Int64 {
    try forward { try engine.retryFailedUploads().int64Value }
  }

  func getLocations(limit: Int64, offset: Int64) throws -> [LocationRecord] {
    try forward { try engine.locations(withLimit: Int(limit), offset: Int(offset)).compactMap(Wire.record) }
  }

  func getCount() throws -> Int64 { Int64(engine.count) }

  func destroyLocations() throws -> Int64 { try forward { try engine.destroyLocations().int64Value } }

  func getOdometer() throws -> Double { engine.odometer }

  func resetOdometer() throws { try forward { try engine.resetOdometer() } }

  func getStationaryAnchor() throws -> StationaryAnchor? {
    guard let coords = engine.stationaryAnchor, coords.count >= 2 else { return nil }
    return StationaryAnchor(latitude: coords[0].doubleValue, longitude: coords[1].doubleValue)
  }

  /// Nothing to do: the engine follows the app's own notifications.
  func setForeground(isForeground: Bool) throws {}

  /// Core Location delivers authorization changes natively.
  func onPermissionsUpdated() throws {}

  func hasReducedAccuracy() throws -> Bool { engine.hasReducedAccuracy }

  func isBackgroundRefreshAvailable() throws -> Bool { engine.isBackgroundRefreshAvailable }

  /// iOS has no such list.
  func isIgnoringBatteryOptimizations() throws -> Bool { true }

  func openBatteryOptimizationSettings() throws {}

  func requestIgnoreBatteryOptimizations() throws -> Bool { false }

  func getBackgroundPowerStatus() throws -> BackgroundPowerStatus {
    BackgroundPowerStatus(
      ignoringBatteryOptimizations: true,
      backgroundRestricted: false,
      standbyBucket: -1,
      standbyBucketRestricted: false,
      isUnrestricted: true
    )
  }

  func getOemPowerGuidance() throws -> OemPowerGuidance {
    OemPowerGuidance(manufacturerGroup: "apple", instructions: "")
  }

  func launchOemPowerSettings() throws -> Bool { false }

  func getBuildInfo() throws -> EngineBuildInfo {
    let fwBundle = Bundle(for: BGLEngine.self)
    let version = (fwBundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
      ?? BGLEngine.coreVersion
    let commit = (fwBundle.object(forInfoDictionaryKey: "BGLGitCommit") as? String)
      ?? (Bundle.main.object(forInfoDictionaryKey: "BGLGitCommit") as? String)
      ?? "unknown"
    let commitMessage = (fwBundle.object(forInfoDictionaryKey: "BGLGitCommitMessage") as? String)
      ?? (Bundle.main.object(forInfoDictionaryKey: "BGLGitCommitMessage") as? String)
      ?? ""
    return EngineBuildInfo(version: version, commit: commit, commitMessage: commitMessage)
  }
}

/// Conversions between the engine's dictionaries and the types that cross the Flutter channel.
enum Wire {
  /// `NSNull` resets a key, so a Dart `null` must not be lost on the way.
  static func settings(_ map: [String: Any?]) -> [String: Any] {
    map.mapValues { $0 ?? NSNull() }
  }

  static func event(_ event: [String: Any]) -> BgEvent? {
    switch event["type"] as? String {
    case "location": return record(event["record"]).map { LocationEvent(record: $0) }
    case "stillFix": return record(event["record"]).map { StillFixEvent(record: $0) }
    case "state": return (event["state"] as? String).map { StateChangeEvent(state: $0) }
    case "activity": return (event["activity"] as? String).map { ActivityChangeEvent(activity: $0) }
    case "sync":
      return SyncEvent(
        status: int(event["status"]), retryable: event["retryable"] as? Bool ?? false,
        count: int(event["count"]), body: event["body"] as? String)
    case "authorizationFailed": return AuthorizationFailedEvent(status: int(event["status"]))
    case "error":
      return ErrorEvent(
        component: event["component"] as? String ?? "engine", message: event["message"] as? String ?? "unknown")
    default: return nil
    }
  }

  static func record(_ value: Any?) -> LocationRecord? {
    guard let map = value as? [String: Any], let latitude = map["latitude"] as? Double,
      let longitude = map["longitude"] as? Double
    else { return nil }
    return LocationRecord(
      uuid: map["uuid"] as? String,
      latitude: latitude,
      longitude: longitude,
      accuracy: map["accuracy"] as? Double ?? 0,
      speed: map["speed"] as? Double ?? -1,
      bearing: map["bearing"] as? Double ?? -1,
      altitude: map["altitude"] as? Double ?? 0,
      timestamp: int(map["timestamp"]),
      isMock: map["isMock"] as? Bool ?? false,
      batteryLevel: map["batteryLevel"] as? Double ?? -1,
      batteryCharging: map["batteryCharging"] as? Bool ?? false,
      motionState: map["motionState"] as? String ?? "UNKNOWN",
      odometer: map["odometer"] as? Double ?? 0)
  }

  private static func int(_ value: Any?) -> Int64 { (value as? NSNumber)?.int64Value ?? 0 }
}
