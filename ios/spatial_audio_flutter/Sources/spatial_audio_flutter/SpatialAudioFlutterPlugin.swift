import AVFoundation
import Foundation

#if os(iOS)
import Flutter
#elseif os(macOS)
import CoreAudio
import FlutterMacOS
#endif

/// Native 3D spatial audio plugin backed by `AVAudioEngine` and `AVAudioEnvironmentNode`.
public final class SpatialAudioFlutterPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private static let methodChannelName = "com.samderlust.spatial_audio_flutter/control"
  private static let eventChannelName = "com.samderlust.spatial_audio_flutter/events"

  private final class SourceNodeEntry {
    let id: String
    let player: AVAudioPlayerNode
    let varispeed: AVAudioUnitVarispeed
    let spatialMixer: AVAudioMixerNode
    let buffer: AVAudioPCMBuffer
    var isLooping: Bool
    var isPaused: Bool = false
    var isPlaying: Bool = false
    var playbackGeneration: UInt64 = 0

    init(
      id: String,
      player: AVAudioPlayerNode,
      varispeed: AVAudioUnitVarispeed,
      spatialMixer: AVAudioMixerNode,
      buffer: AVAudioPCMBuffer,
      isLooping: Bool
    ) {
      self.id = id
      self.player = player
      self.varispeed = varispeed
      self.spatialMixer = spatialMixer
      self.buffer = buffer
      self.isLooping = isLooping
    }
  }

  private let engine = AVAudioEngine()
  private let environment = AVAudioEnvironmentNode()
  private let stateLock = NSLock()
  private let decodeQueue = DispatchQueue(
    label: "com.samderlust.spatial_audio_flutter.decode",
    qos: .userInitiated
  )

  private var isGraphConfigured = false
  private var isInitialized = false
  private var mixWithOthers = true
  private var defaultRenderingAlgorithm: AVAudio3DMixingRenderingAlgorithm = .HRTFHQ
  private var sources: [String: SourceNodeEntry] = [:]
  private var sourceCounter: UInt64 = 0

  private var eventSink: FlutterEventSink?
  private var configurationChangeObserver: NSObjectProtocol?

  #if os(iOS)
  private var routeChangeObserver: NSObjectProtocol?
  private var interruptionObserver: NSObjectProtocol?
  #elseif os(macOS)
  private var defaultOutputListenerBlock: AudioObjectPropertyListenerBlock?
  private let audioListenerQueue = DispatchQueue(
    label: "com.samderlust.spatial_audio_flutter.coreaudio"
  )
  #endif

  deinit {
    removeAudioObservers()
    teardownEngine()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = SpatialAudioFlutterPlugin()
    #if os(iOS)
    let messenger = registrar.messenger()
    #else
    let messenger = registrar.messenger
    #endif

    let methodChannel = FlutterMethodChannel(
      name: methodChannelName,
      binaryMessenger: messenger
    )
    registrar.addMethodCallDelegate(instance, channel: methodChannel)

    let eventChannel = FlutterEventChannel(
      name: eventChannelName,
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "initialize":
      handleInitialize(args: args, result: result)
    case "start":
      handleStart(result: result)
    case "stop":
      handleStop(result: result)
    case "dispose":
      teardownEngine()
      result(nil)
    case "getCapabilities":
      result(currentCapabilities())
    case "setListenerPosition":
      let x = (args["x"] as? NSNumber)?.floatValue ?? 0.0
      let y = (args["y"] as? NSNumber)?.floatValue ?? 0.0
      let z = (args["z"] as? NSNumber)?.floatValue ?? 0.0
      stateLock.lock()
      environment.listenerPosition = AVAudio3DPoint(x: x, y: y, z: z)
      stateLock.unlock()
      result(nil)
    case "setListenerOrientation":
      let pitchDeg = (args["pitchDeg"] as? NSNumber)?.floatValue ?? 0.0
      let rollDeg = (args["rollDeg"] as? NSNumber)?.floatValue ?? 0.0
      let yawDeg = (args["yawDeg"] as? NSNumber)?.floatValue ?? 0.0
      stateLock.lock()
      // Match airpods_motion_flutter sign convention (-yaw = Left, +yaw = Right).
      environment.listenerAngularOrientation = AVAudio3DAngularOrientation(
        yaw: -yawDeg,
        pitch: pitchDeg,
        roll: rollDeg
      )
      stateLock.unlock()
      result(nil)
    case "setReverb":
      stateLock.lock()
      applyReverbConfig(args)
      stateLock.unlock()
      result(nil)
    case "setDistanceAttenuation":
      stateLock.lock()
      applyDistanceAttenuation(args)
      stateLock.unlock()
      result(nil)
    case "loadFile":
      handleLoadFile(args: args, result: result)
    case "loadBytes":
      handleLoadBytes(args: args, result: result)
    case "removeAllSources":
      removeAllSourcesLocked()
      result(nil)
    case "playSource":
      handlePlaySource(args: args, result: result)
    case "pauseSource":
      handlePauseSource(args: args, result: result)
    case "stopSource":
      handleStopSource(args: args, result: result)
    case "setSourcePosition":
      handleSetSourcePosition(args: args, result: result)
    case "setSourceVolume":
      handleSetSourceVolume(args: args, result: result)
    case "setSourceRate":
      handleSetSourceRate(args: args, result: result)
    case "setSourceObstruction":
      handleSetSourceObstruction(args: args, result: result)
    case "setSourceOcclusion":
      handleSetSourceOcclusion(args: args, result: result)
    case "setSourceRenderingAlgorithm":
      handleSetSourceRenderingAlgorithm(args: args, result: result)
    case "removeSource":
      handleRemoveSource(args: args, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    self.eventSink = events
    installAudioObservers()
    emitRouteChanged()
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    removeAudioObservers()
    return nil
  }

  // MARK: - Lifecycle & Configuration

  private func handleInitialize(args: [String: Any], result: @escaping FlutterResult) {
    let algorithmRaw = args["defaultRenderingAlgorithm"] as? String
    let mix = (args["mixWithOthers"] as? NSNumber)?.boolValue ?? true
    let attenuationArgs = args["distanceAttenuation"] as? [String: Any] ?? [:]
    let reverbArgs = args["reverb"] as? [String: Any] ?? [:]

    do {
      try configureAudioSessionIfNeeded(mixWithOthers: mix)

      stateLock.lock()
      mixWithOthers = mix
      defaultRenderingAlgorithm = parseRenderingAlgorithm(algorithmRaw)
      ensureGraphConfiguredLocked()
      applyDistanceAttenuation(attenuationArgs)
      applyReverbConfig(reverbArgs)
      isInitialized = true
      stateLock.unlock()

      result(true)
    } catch {
      emitError(code: "INITIALIZE_FAILED", message: error.localizedDescription)
      result(
        FlutterError(
          code: "INITIALIZE_FAILED",
          message: error.localizedDescription,
          details: nil
        )
      )
    }
  }

  private func handleStart(result: @escaping FlutterResult) {
    do {
      try ensureEngineRunning()
      result(true)
    } catch {
      emitError(code: "ENGINE_START_FAILED", message: error.localizedDescription)
      result(
        FlutterError(
          code: "ENGINE_START_FAILED",
          message: error.localizedDescription,
          details: nil
        )
      )
    }
  }

  private func handleStop(result: @escaping FlutterResult) {
    stateLock.lock()
    for entry in sources.values {
      entry.playbackGeneration &+= 1
      entry.player.stop()
      entry.isPlaying = false
      entry.isPaused = false
    }
    if engine.isRunning {
      engine.stop()
    }
    stateLock.unlock()
    result(nil)
  }

  private func teardownEngine() {
    removeAllSourcesLocked()
    stateLock.lock()
    if engine.isRunning {
      engine.stop()
    }
    if isGraphConfigured {
      engine.detach(environment)
      isGraphConfigured = false
    }
    isInitialized = false
    stateLock.unlock()
  }

  private func ensureGraphConfiguredLocked() {
    guard !isGraphConfigured else { return }
    engine.attach(environment)
    engine.connect(environment, to: engine.mainMixerNode, format: nil)
    environment.listenerPosition = AVAudio3DPoint(x: 0, y: 0, z: 0)
    environment.listenerAngularOrientation = AVAudio3DAngularOrientation(
      yaw: 0,
      pitch: 0,
      roll: 0
    )
    isGraphConfigured = true
  }

  private func ensureEngineRunning() throws {
    try configureAudioSessionIfNeeded(mixWithOthers: mixWithOthers)
    stateLock.lock()
    ensureGraphConfiguredLocked()
    let needsStart = !engine.isRunning
    stateLock.unlock()
    if needsStart {
      engine.prepare()
      try engine.start()
    }
  }

  private func configureAudioSessionIfNeeded(mixWithOthers: Bool) throws {
    #if os(iOS)
    let session = AVAudioSession.sharedInstance()
    var options: AVAudioSession.CategoryOptions = []
    if mixWithOthers {
      options.insert(.mixWithOthers)
    }
    try session.setCategory(.playback, mode: .default, options: options)
    try session.setActive(true)
    #endif
  }

  // MARK: - Audio Loading & Mono Downmix

  private func handleLoadFile(args: [String: Any], result: @escaping FlutterResult) {
    guard let path = args["path"] as? String, !path.isEmpty else {
      result(
        FlutterError(
          code: "INVALID_ARGUMENTS",
          message: "Missing required 'path' argument.",
          details: nil
        )
      )
      return
    }
    guard FileManager.default.fileExists(atPath: path) else {
      result(
        FlutterError(
          code: "FILE_NOT_FOUND",
          message: "Audio file does not exist at path: \(path)",
          details: nil
        )
      )
      return
    }

    let url = URL(fileURLWithPath: path)
    loadSourceFromURL(url, args: args, result: result)
  }

  private struct SourceLoadParams {
    let requestedId: String?
    let x: Float
    let y: Float
    let z: Float
    let volume: Float
    let loop: Bool
    let spatialize: Bool

    init(args: [String: Any]) {
      let positionMap = args["position"] as? [String: Any] ?? [:]
      self.requestedId = args["id"] as? String
      self.x = (positionMap["x"] as? NSNumber)?.floatValue ?? 0.0
      self.y = (positionMap["y"] as? NSNumber)?.floatValue ?? 0.0
      self.z = (positionMap["z"] as? NSNumber)?.floatValue ?? 0.0
      self.volume = max(0.0, min(1.0, (args["volume"] as? NSNumber)?.floatValue ?? 1.0))
      self.loop = (args["loop"] as? NSNumber)?.boolValue ?? false
      self.spatialize = (args["spatialize"] as? NSNumber)?.boolValue ?? true
    }
  }

  private func handleLoadBytes(args: [String: Any], result: @escaping FlutterResult) {
    guard let typedData = args["bytes"] as? FlutterStandardTypedData else {
      result(
        FlutterError(
          code: "INVALID_ARGUMENTS",
          message: "Missing required 'bytes' argument.",
          details: nil
        )
      )
      return
    }

    let rawExt = (args["fileExtension"] as? String ?? "wav")
      .trimmingCharacters(in: CharacterSet(charactersIn: "."))
    let fileExtension = rawExt.isEmpty ? "wav" : rawExt
    let tempURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("spatial_audio_\(UUID().uuidString)")
      .appendingPathExtension(fileExtension)
    let data = typedData.data
    let params = SourceLoadParams(args: args)

    decodeQueue.async { [weak self] in
      defer { try? FileManager.default.removeItem(at: tempURL) }
      guard let self else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "ENGINE_DISPOSED",
              message: "Plugin was deallocated while loading audio.",
              details: nil
            )
          )
        }
        return
      }
      do {
        try data.write(to: tempURL, options: .atomic)
      } catch {
        self.reportDecodeErrorOnMain(error, result: result)
        return
      }
      self.decodeAndAttachOnQueue(from: tempURL, params: params, result: result)
    }
  }

  private func loadSourceFromURL(
    _ url: URL,
    args: [String: Any],
    result: @escaping FlutterResult
  ) {
    let params = SourceLoadParams(args: args)
    decodeQueue.async { [weak self] in
      guard let self else {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "ENGINE_DISPOSED",
              message: "Plugin was deallocated while loading audio.",
              details: nil
            )
          )
        }
        return
      }
      self.decodeAndAttachOnQueue(from: url, params: params, result: result)
    }
  }

  private func decodeAndAttachOnQueue(
    from url: URL,
    params: SourceLoadParams,
    result: @escaping FlutterResult
  ) {
    do {
      let decoded = try decodeBuffer(from: url, forceMono: params.spatialize)
      DispatchQueue.main.async { [weak self] in
        guard let self else {
          result(
            FlutterError(
              code: "ENGINE_DISPOSED",
              message: "Plugin was deallocated while loading audio.",
              details: nil
            )
          )
          return
        }
        let sourceId = self.attachDecodedSource(decoded, params: params)
        result(sourceId)
      }
    } catch {
      reportDecodeErrorOnMain(error, result: result)
    }
  }

  private func attachDecodedSource(
    _ decoded: AVAudioPCMBuffer,
    params: SourceLoadParams
  ) -> String {
    stateLock.lock()
    ensureGraphConfiguredLocked()

    let sourceId: String
    if let requestedId = params.requestedId, !requestedId.isEmpty {
      sourceId = requestedId
    } else {
      sourceCounter &+= 1
      sourceId = "source_\(sourceCounter)"
    }

    if let existing = sources.removeValue(forKey: sourceId) {
      detachEntryLocked(existing)
    }

    let player = AVAudioPlayerNode()
    let varispeed = AVAudioUnitVarispeed()
    varispeed.rate = 1.0
    varispeed.bypass = true
    let spatialMixer = AVAudioMixerNode()

    engine.attach(player)
    engine.attach(varispeed)
    engine.attach(spatialMixer)

    let format = decoded.format
    engine.connect(player, to: varispeed, format: format)
    engine.connect(varispeed, to: spatialMixer, format: format)
    engine.connect(spatialMixer, to: environment, format: format)

    spatialMixer.position = AVAudio3DPoint(x: params.x, y: params.y, z: params.z)
    spatialMixer.volume = params.volume
    spatialMixer.renderingAlgorithm = params.spatialize
      ? defaultRenderingAlgorithm
      : .stereoPassThrough
    spatialMixer.sourceMode = params.spatialize ? .spatializeIfMono : .bypass

    let entry = SourceNodeEntry(
      id: sourceId,
      player: player,
      varispeed: varispeed,
      spatialMixer: spatialMixer,
      buffer: decoded,
      isLooping: params.loop
    )
    sources[sourceId] = entry
    stateLock.unlock()

    return sourceId
  }

  private func reportDecodeErrorOnMain(_ error: Error, result: @escaping FlutterResult) {
    let message = error.localizedDescription
    DispatchQueue.main.async { [weak self] in
      self?.emitError(code: "AUDIO_DECODE_ERROR", message: message)
      result(
        FlutterError(
          code: "AUDIO_DECODE_ERROR",
          message: message,
          details: nil
        )
      )
    }
  }

  private func decodeBuffer(from url: URL, forceMono: Bool) throws -> AVAudioPCMBuffer {
    let audioFile = try AVAudioFile(forReading: url)
    let frameCount = AVAudioFrameCount(audioFile.length)
    guard frameCount > 0 else {
      throw NSError(
        domain: "SpatialAudioFlutterPlugin",
        code: -1,
        userInfo: [NSLocalizedDescriptionKey: "Audio file contains zero frames."]
      )
    }

    let processingFormat = audioFile.processingFormat
    guard let rawBuffer = AVAudioPCMBuffer(
      pcmFormat: processingFormat,
      frameCapacity: frameCount
    ) else {
      throw NSError(
        domain: "SpatialAudioFlutterPlugin",
        code: -2,
        userInfo: [NSLocalizedDescriptionKey: "Failed to allocate audio PCM buffer."]
      )
    }
    try audioFile.read(into: rawBuffer)

    let floatBuffer = try ensureFloat32NonInterleaved(rawBuffer)
    if !forceMono || floatBuffer.format.channelCount <= 1 {
      return floatBuffer
    }

    return try downmixToMono(floatBuffer)
  }

  private func ensureFloat32NonInterleaved(_ buffer: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
    let format = buffer.format
    if format.commonFormat == .pcmFormatFloat32 && !format.isInterleaved {
      return buffer
    }

    guard let targetFormat = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: format.sampleRate,
      channels: format.channelCount,
      interleaved: false
    ),
    let converter = AVAudioConverter(from: format, to: targetFormat),
    let converted = AVAudioPCMBuffer(
      pcmFormat: targetFormat,
      frameCapacity: buffer.frameLength
    ) else {
      throw NSError(
        domain: "SpatialAudioFlutterPlugin",
        code: -3,
        userInfo: [NSLocalizedDescriptionKey: "Failed to convert buffer to float32 PCM."]
      )
    }

    var consumed = false
    var convError: NSError?
    converter.convert(to: converted, error: &convError) { _, outStatus in
      if consumed {
        outStatus.pointee = .endOfStream
        return nil
      }
      consumed = true
      outStatus.pointee = .haveData
      return buffer
    }
    if let convError {
      throw convError
    }
    return converted
  }

  private func downmixToMono(_ buffer: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
    guard let monoFormat = AVAudioFormat(
      commonFormat: .pcmFormatFloat32,
      sampleRate: buffer.format.sampleRate,
      channels: 1,
      interleaved: false
    ),
    let monoBuffer = AVAudioPCMBuffer(
      pcmFormat: monoFormat,
      frameCapacity: buffer.frameLength
    ) else {
      throw NSError(
        domain: "SpatialAudioFlutterPlugin",
        code: -4,
        userInfo: [NSLocalizedDescriptionKey: "Failed to allocate mono PCM buffer."]
      )
    }

    let channelCount = Int(buffer.format.channelCount)
    let frameCount = Int(buffer.frameLength)
    monoBuffer.frameLength = buffer.frameLength

    if channelCount > 0,
       frameCount > 0,
       let srcChannels = buffer.floatChannelData,
       let dst = monoBuffer.floatChannelData?[0] {
      let scale = 1.0 / Float(channelCount)
      for frame in 0..<frameCount {
        var sum: Float = 0.0
        for ch in 0..<channelCount {
          sum += srcChannels[ch][frame]
        }
        dst[frame] = sum * scale
      }
    }

    return monoBuffer
  }

  // MARK: - Source Playback & Parameters

  private func handlePlaySource(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }

    do {
      try ensureEngineRunning()
    } catch {
      emitError(code: "ENGINE_START_FAILED", message: error.localizedDescription)
      result(
        FlutterError(
          code: "ENGINE_START_FAILED",
          message: error.localizedDescription,
          details: nil
        )
      )
      return
    }

    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }

    let requestedLoop = (args["loop"] as? NSNumber)?.boolValue ?? entry.isLooping
    let canResumePaused = entry.isPaused && requestedLoop == entry.isLooping

    if canResumePaused {
      entry.isPaused = false
      entry.isPlaying = true
      entry.player.play()
      stateLock.unlock()
      result(nil)
      return
    }

    entry.playbackGeneration &+= 1
    let generation = entry.playbackGeneration
    entry.isLooping = requestedLoop
    entry.isPaused = false
    entry.isPlaying = true
    entry.player.stop()

    if requestedLoop {
      entry.player.scheduleBuffer(entry.buffer, at: nil, options: .loops, completionHandler: nil)
    } else {
      entry.player.scheduleBuffer(
        entry.buffer,
        at: nil,
        options: [],
        completionCallbackType: .dataPlayedBack
      ) { [weak self] _ in
        self?.handleBufferPlaybackCompleted(sourceId: id, generation: generation)
      }
    }

    entry.player.play()
    stateLock.unlock()
    result(nil)
  }

  private func handleBufferPlaybackCompleted(sourceId: String, generation: UInt64) {
    var shouldEmit = false
    stateLock.lock()
    if let entry = sources[sourceId],
       entry.playbackGeneration == generation,
       entry.isPlaying,
       !entry.isLooping {
      entry.isPlaying = false
      entry.isPaused = false
      shouldEmit = true
    }
    stateLock.unlock()

    if shouldEmit {
      DispatchQueue.main.async { [weak self] in
        self?.eventSink?([
          "type": "sourceCompleted",
          "sourceId": sourceId,
        ])
      }
    }
  }

  private func handlePauseSource(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    if entry.isPlaying {
      entry.player.pause()
      entry.isPaused = true
      entry.isPlaying = false
    }
    stateLock.unlock()
    result(nil)
  }

  private func handleStopSource(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    entry.playbackGeneration &+= 1
    entry.player.stop()
    entry.isPlaying = false
    entry.isPaused = false
    stateLock.unlock()
    result(nil)
  }

  private func handleSetSourcePosition(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    let x = (args["x"] as? NSNumber)?.floatValue ?? 0.0
    let y = (args["y"] as? NSNumber)?.floatValue ?? 0.0
    let z = (args["z"] as? NSNumber)?.floatValue ?? 0.0

    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    entry.spatialMixer.position = AVAudio3DPoint(x: x, y: y, z: z)
    stateLock.unlock()
    result(nil)
  }

  private func handleSetSourceVolume(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    let volume = max(0.0, min(1.0, (args["volume"] as? NSNumber)?.floatValue ?? 1.0))

    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    entry.spatialMixer.volume = volume
    stateLock.unlock()
    result(nil)
  }

  private func handleSetSourceRate(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    let rate = max(0.25, min(4.0, (args["rate"] as? NSNumber)?.floatValue ?? 1.0))

    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    entry.varispeed.rate = rate
    entry.varispeed.bypass = abs(rate - 1.0) < 0.001
    stateLock.unlock()
    result(nil)
  }

  private func handleSetSourceObstruction(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    let dB = max(-100.0, min(0.0, (args["dB"] as? NSNumber)?.floatValue ?? 0.0))

    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    entry.spatialMixer.obstruction = dB
    stateLock.unlock()
    result(nil)
  }

  private func handleSetSourceOcclusion(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    let dB = max(-100.0, min(0.0, (args["dB"] as? NSNumber)?.floatValue ?? 0.0))

    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    entry.spatialMixer.occlusion = dB
    stateLock.unlock()
    result(nil)
  }

  private func handleSetSourceRenderingAlgorithm(
    args: [String: Any],
    result: @escaping FlutterResult
  ) {
    guard let id = args["id"] as? String else {
      result(missingSourceError(nil))
      return
    }
    let algorithm = parseRenderingAlgorithm(args["algorithm"] as? String)

    stateLock.lock()
    guard let entry = sources[id] else {
      stateLock.unlock()
      result(missingSourceError(id))
      return
    }
    entry.spatialMixer.renderingAlgorithm = algorithm
    entry.spatialMixer.sourceMode = algorithm == .stereoPassThrough
      ? .bypass
      : .spatializeIfMono
    stateLock.unlock()
    result(nil)
  }

  private func handleRemoveSource(args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? String else {
      result(nil)
      return
    }
    stateLock.lock()
    if let entry = sources.removeValue(forKey: id) {
      detachEntryLocked(entry)
    }
    stateLock.unlock()
    result(nil)
  }

  private func removeAllSourcesLocked() {
    stateLock.lock()
    let entries = Array(sources.values)
    sources.removeAll()
    for entry in entries {
      detachEntryLocked(entry)
    }
    stateLock.unlock()
  }

  private func detachEntryLocked(_ entry: SourceNodeEntry) {
    entry.playbackGeneration &+= 1
    entry.player.stop()
    engine.detach(entry.player)
    engine.detach(entry.varispeed)
    engine.detach(entry.spatialMixer)
  }

  // MARK: - Environment Parameter Mapping

  private func applyReverbConfig(_ args: [String: Any]) {
    let enabled = (args["enabled"] as? NSNumber)?.boolValue ?? false
    let presetRaw = args["preset"] as? String
    let levelPercent = max(0.0, min(100.0, (args["levelPercent"] as? NSNumber)?.doubleValue ?? 20.0))

    if !enabled || presetRaw == "none" {
      environment.reverbParameters.enable = false
      return
    }

    let preset = parseReverbPreset(presetRaw)
    environment.reverbParameters.loadFactoryReverbPreset(preset)
    environment.reverbParameters.enable = true
    // AVAudioEnvironmentReverbParameters.level expects decibels (-40..40 dB).
    let levelDb: Float = levelPercent <= 0.01
      ? -40.0
      : max(-40.0, min(0.0, Float(20.0 * log10(levelPercent / 100.0))))
    environment.reverbParameters.level = levelDb
  }

  private func applyDistanceAttenuation(_ args: [String: Any]) {
    let modelRaw = args["model"] as? String
    let refDist = max(0.01, (args["referenceDistance"] as? NSNumber)?.floatValue ?? 1.0)
    let maxDist = max(refDist, (args["maximumDistance"] as? NSNumber)?.floatValue ?? 100.0)
    let rolloff = max(0.0, (args["rolloffFactor"] as? NSNumber)?.floatValue ?? 1.0)

    let params = environment.distanceAttenuationParameters
    switch modelRaw {
    case "linear":
      params.distanceAttenuationModel = .linear
    case "exponential":
      params.distanceAttenuationModel = .exponential
    default:
      params.distanceAttenuationModel = .inverse
    }
    params.referenceDistance = refDist
    params.maximumDistance = maxDist
    params.rolloffFactor = rolloff
  }

  private func parseRenderingAlgorithm(_ value: String?) -> AVAudio3DMixingRenderingAlgorithm {
    switch value {
    case "auto":
      return .auto
    case "hrtf":
      return .HRTF
    case "sphericalHead":
      return .sphericalHead
    case "equalPowerPanning":
      return .equalPowerPanning
    case "stereoPassThrough":
      return .stereoPassThrough
    case "hrtfHQ", nil:
      return .HRTFHQ
    default:
      return .HRTFHQ
    }
  }

  private func parseReverbPreset(_ value: String?) -> AVAudioUnitReverbPreset {
    switch value {
    case "smallRoom":
      return .smallRoom
    case "largeRoom":
      return .largeRoom
    case "mediumHall":
      return .mediumHall
    case "largeHall":
      return .largeHall
    case "cathedral":
      return .cathedral
    case "plate":
      return .plate
    case "mediumChamber":
      return .mediumChamber
    case "largeChamber":
      return .largeChamber
    case "mediumRoom", nil:
      return .mediumRoom
    default:
      return .mediumRoom
    }
  }

  // MARK: - Capabilities & Audio Route Observation

  private func currentCapabilities() -> [String: Any] {
    #if os(iOS)
    let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
    let primary = outputs.first
    let routeName = primary?.portName ?? "Speaker"
    let isHeadphones = outputs.contains {
      $0.portType == .headphones
        || $0.portType == .bluetoothA2DP
        || $0.portType == .bluetoothHFP
        || $0.portType == .bluetoothLE
        || $0.portType == .usbAudio
    }
    var isSpatialAudioEnabled = false
    if #available(iOS 15.0, *) {
      isSpatialAudioEnabled = outputs.contains { $0.isSpatialAudioEnabled }
    }
    return [
      "isSupported": true,
      "isSpatialAudioEnabled": isSpatialAudioEnabled,
      "routeName": routeName,
      "isHeadphonesConnected": isHeadphones,
    ]
    #elseif os(macOS)
    let macRoute = macOSDefaultOutputInfo()
    return [
      "isSupported": true,
      "isSpatialAudioEnabled": macRoute.isBluetooth,
      "routeName": macRoute.name ?? "Built-in Output",
      "isHeadphonesConnected": macRoute.isHeadphones,
    ]
    #endif
  }

  #if os(macOS)
  private func macOSDefaultOutputInfo() -> (
    isBluetooth: Bool,
    isHeadphones: Bool,
    name: String?
  ) {
    var deviceId = AudioDeviceID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var defaultOutputAddress = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDefaultOutputDevice,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    let status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &defaultOutputAddress,
      0,
      nil,
      &size,
      &deviceId
    )
    guard status == noErr, deviceId != AudioDeviceID(kAudioObjectUnknown) else {
      return (false, false, nil)
    }

    var nameRef: Unmanaged<CFString>?
    var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    var nameAddress = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyDeviceNameCFString,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    let nameStatus = AudioObjectGetPropertyData(
      deviceId,
      &nameAddress,
      0,
      nil,
      &nameSize,
      &nameRef
    )
    let deviceName = nameStatus == noErr ? (nameRef?.takeRetainedValue() as String?) : nil

    var transportType: UInt32 = 0
    var transportSize = UInt32(MemoryLayout<UInt32>.size)
    var transportAddress = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyTransportType,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    let transportStatus = AudioObjectGetPropertyData(
      deviceId,
      &transportAddress,
      0,
      nil,
      &transportSize,
      &transportType
    )
    let isBluetooth = transportStatus == noErr
      && (transportType == kAudioDeviceTransportTypeBluetooth
        || transportType == kAudioDeviceTransportTypeBluetoothLE)

    let lowerName = (deviceName ?? "").lowercased()
    let nameIndicatesHeadphones = lowerName.contains("headphone")
      || lowerName.contains("airpods")
      || lowerName.contains("beats")
      || lowerName.contains("earpods")
    let isHeadphones = isBluetooth || nameIndicatesHeadphones
    return (isBluetooth, isHeadphones, deviceName)
  }
  #endif

  private func installAudioObservers() {
    removeAudioObservers()
    let center = NotificationCenter.default
    configurationChangeObserver = center.addObserver(
      forName: .AVAudioEngineConfigurationChange,
      object: engine,
      queue: .main
    ) { [weak self] _ in
      self?.handleEngineConfigurationChange()
    }
    #if os(iOS)
    let session = AVAudioSession.sharedInstance()
    routeChangeObserver = center.addObserver(
      forName: AVAudioSession.routeChangeNotification,
      object: session,
      queue: .main
    ) { [weak self] _ in
      self?.emitRouteChanged()
    }
    interruptionObserver = center.addObserver(
      forName: AVAudioSession.interruptionNotification,
      object: session,
      queue: .main
    ) { [weak self] notification in
      self?.handleAudioInterruption(notification)
    }
    #elseif os(macOS)
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDefaultOutputDevice,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
      DispatchQueue.main.async { [weak self] in
        self?.emitRouteChanged()
      }
    }
    let status = AudioObjectAddPropertyListenerBlock(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      audioListenerQueue,
      block
    )
    if status == noErr {
      defaultOutputListenerBlock = block
    }
    #endif
  }

  private func removeAudioObservers() {
    let center = NotificationCenter.default
    if let configurationChangeObserver {
      center.removeObserver(configurationChangeObserver)
      self.configurationChangeObserver = nil
    }
    #if os(iOS)
    if let routeChangeObserver {
      center.removeObserver(routeChangeObserver)
      self.routeChangeObserver = nil
    }
    if let interruptionObserver {
      center.removeObserver(interruptionObserver)
      self.interruptionObserver = nil
    }
    #elseif os(macOS)
    if let block = defaultOutputListenerBlock {
      var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
      )
      AudioObjectRemovePropertyListenerBlock(
        AudioObjectID(kAudioObjectSystemObject),
        &address,
        audioListenerQueue,
        block
      )
      defaultOutputListenerBlock = nil
    }
    #endif
  }

  private func handleEngineConfigurationChange() {
    stateLock.lock()
    let shouldRestart = isInitialized && sources.values.contains { $0.isPlaying }
    stateLock.unlock()
    guard shouldRestart else { return }

    if (try? ensureEngineRunning()) != nil {
      stateLock.lock()
      if engine.isRunning {
        resumePlayingSourcesLocked()
      }
      stateLock.unlock()
    }
  }

  private func resumePlayingSourcesLocked() {
    for entry in sources.values where entry.isPlaying {
      if !entry.player.isPlaying && entry.isLooping {
        entry.player.stop()
        entry.player.scheduleBuffer(
          entry.buffer,
          at: nil,
          options: .loops,
          completionHandler: nil
        )
      }
      entry.player.play()
    }
  }

  #if os(iOS)
  private func handleAudioInterruption(_ notification: Notification) {
    guard let userInfo = notification.userInfo,
          let typeRaw = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
      return
    }

    switch type {
    case .began:
      DispatchQueue.main.async { [weak self] in
        self?.eventSink?(["type": "interruptionBegan"])
      }
    case .ended:
      let optionsRaw = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
      let shouldResume = options.contains(.shouldResume)
      if shouldResume, (try? ensureEngineRunning()) != nil {
        stateLock.lock()
        if engine.isRunning {
          resumePlayingSourcesLocked()
        }
        stateLock.unlock()
      }
      DispatchQueue.main.async { [weak self] in
        self?.eventSink?([
          "type": "interruptionEnded",
          "shouldResume": shouldResume,
        ])
      }
    @unknown default:
      break
    }
  }
  #endif

  private func emitRouteChanged() {
    let payload: [String: Any] = [
      "type": "routeChanged",
      "capabilities": currentCapabilities(),
    ]
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(payload)
    }
  }

  private func emitError(code: String, message: String) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?([
        "type": "error",
        "code": code,
        "message": message,
      ])
    }
  }

  private func missingSourceError(_ id: String?) -> FlutterError {
    let suffix = id.map { ": \($0)" } ?? ""
    return FlutterError(
      code: "SOURCE_NOT_FOUND",
      message: "Audio source not found\(suffix).",
      details: nil
    )
  }
}
