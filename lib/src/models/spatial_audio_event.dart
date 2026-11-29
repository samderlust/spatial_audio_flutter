import 'spatial_audio_capabilities.dart';

/// Event kinds emitted over the native spatial audio EventChannel.
enum SpatialAudioEventType {
  /// The active audio output route changed (e.g. headphones connected/removed).
  routeChanged,

  /// An OS audio session interruption began (e.g. incoming phone call).
  interruptionBegan,

  /// An OS audio session interruption ended.
  interruptionEnded,

  /// A non-looping audio source finished playing to the end of its buffer.
  sourceCompleted,

  /// A native audio engine or decoding error occurred.
  error,
}

/// Base type for native events emitted by `SpatialAudioEngine.eventStream`.
sealed class SpatialAudioEvent {
  const SpatialAudioEvent();

  /// Deserializes a [SpatialAudioEvent] from a native EventChannel payload map.
  factory SpatialAudioEvent.fromMap(Map<String, dynamic> map) {
    final type = map['type'] as String?;
    switch (type) {
      case 'routeChanged':
        final capMap = map['capabilities'];
        final capabilities =
            capMap is Map
                ? SpatialAudioCapabilities.fromMap(
                  Map<String, dynamic>.from(capMap),
                )
                : SpatialAudioCapabilities.fromMap(map);
        return SpatialRouteChangedEvent(capabilities: capabilities);
      case 'interruptionBegan':
        return const SpatialInterruptionBeganEvent();
      case 'interruptionEnded':
        return SpatialInterruptionEndedEvent(
          shouldResume: (map['shouldResume'] as bool?) ?? false,
        );
      case 'sourceCompleted':
        return SpatialSourceCompletedEvent(
          sourceId: (map['sourceId'] as String?) ?? '',
        );
      case 'error':
      default:
        return SpatialAudioErrorEvent(
          code: (map['code'] as String?) ?? 'unknown',
          message:
              (map['message'] as String?) ??
              'Unknown spatial audio event${type != null ? ' ($type)' : ''}.',
        );
    }
  }

  /// Discriminator for this event.
  SpatialAudioEventType get type;
}

/// Emitted when the active audio output route changes.
final class SpatialRouteChangedEvent extends SpatialAudioEvent {
  /// Creates a [SpatialRouteChangedEvent].
  const SpatialRouteChangedEvent({required this.capabilities});

  /// Updated audio route capabilities snapshot.
  final SpatialAudioCapabilities capabilities;

  @override
  SpatialAudioEventType get type => SpatialAudioEventType.routeChanged;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialRouteChangedEvent &&
          runtimeType == other.runtimeType &&
          capabilities == other.capabilities;

  @override
  int get hashCode => capabilities.hashCode;

  @override
  String toString() => 'SpatialRouteChangedEvent(capabilities: $capabilities)';
}

/// Emitted when an audio session interruption begins (iOS).
final class SpatialInterruptionBeganEvent extends SpatialAudioEvent {
  /// Creates a [SpatialInterruptionBeganEvent].
  const SpatialInterruptionBeganEvent();

  @override
  SpatialAudioEventType get type => SpatialAudioEventType.interruptionBegan;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialInterruptionBeganEvent &&
          runtimeType == other.runtimeType;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'SpatialInterruptionBeganEvent()';
}

/// Emitted when an audio session interruption ends (iOS).
final class SpatialInterruptionEndedEvent extends SpatialAudioEvent {
  /// Creates a [SpatialInterruptionEndedEvent].
  const SpatialInterruptionEndedEvent({required this.shouldResume});

  /// Whether iOS indicates playback should resume.
  final bool shouldResume;

  @override
  SpatialAudioEventType get type => SpatialAudioEventType.interruptionEnded;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialInterruptionEndedEvent &&
          runtimeType == other.runtimeType &&
          shouldResume == other.shouldResume;

  @override
  int get hashCode => shouldResume.hashCode;

  @override
  String toString() =>
      'SpatialInterruptionEndedEvent(shouldResume: $shouldResume)';
}

/// Emitted when a non-looping source finishes playing its scheduled buffer.
final class SpatialSourceCompletedEvent extends SpatialAudioEvent {
  /// Creates a [SpatialSourceCompletedEvent].
  const SpatialSourceCompletedEvent({required this.sourceId});

  /// Identifier of the source that finished playing.
  final String sourceId;

  @override
  SpatialAudioEventType get type => SpatialAudioEventType.sourceCompleted;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialSourceCompletedEvent &&
          runtimeType == other.runtimeType &&
          sourceId == other.sourceId;

  @override
  int get hashCode => sourceId.hashCode;

  @override
  String toString() => 'SpatialSourceCompletedEvent(sourceId: $sourceId)';
}

/// Emitted when a native audio engine or channel error occurs.
final class SpatialAudioErrorEvent extends SpatialAudioEvent {
  /// Creates a [SpatialAudioErrorEvent].
  const SpatialAudioErrorEvent({required this.code, required this.message});

  /// Error code reported by the platform layer.
  final String code;

  /// Human-readable error message.
  final String message;

  @override
  SpatialAudioEventType get type => SpatialAudioEventType.error;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialAudioErrorEvent &&
          runtimeType == other.runtimeType &&
          code == other.code &&
          message == other.message;

  @override
  int get hashCode => Object.hash(code, message);

  @override
  String toString() => 'SpatialAudioErrorEvent(code: $code, message: $message)';
}
