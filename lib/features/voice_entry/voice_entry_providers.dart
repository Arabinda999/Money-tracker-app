import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'voice_entry_service.dart';

/// Provider for the voice entry service singleton.
final voiceEntryServiceProvider = Provider<VoiceEntryService>((ref) {
  return VoiceEntryService();
});

/// Provider for speech recognition availability.
final speechAvailableProvider = FutureProvider<bool>((ref) async {
  final service = ref.read(voiceEntryServiceProvider);
  try {
    return await service.initialize();
  } catch (_) {
    // No recogniser / missing plugin on this platform.
    return false;
  }
});

/// State for an active voice entry session.
class VoiceEntryState {
  final bool isListening;
  final String recognizedText;
  final bool isFinal;
  final VoiceParsedTransaction? parsed;
  final String? error;

  const VoiceEntryState({
    this.isListening = false,
    this.recognizedText = '',
    this.isFinal = false,
    this.parsed,
    this.error,
  });

  VoiceEntryState copyWith({
    bool? isListening,
    String? recognizedText,
    bool? isFinal,
    VoiceParsedTransaction? parsed,
    String? error,
  }) {
    return VoiceEntryState(
      isListening: isListening ?? this.isListening,
      recognizedText: recognizedText ?? this.recognizedText,
      isFinal: isFinal ?? this.isFinal,
      parsed: parsed ?? this.parsed,
      error: error ?? this.error,
    );
  }
}

/// Controller for voice entry sessions.
class VoiceEntryController extends Notifier<VoiceEntryState> {
  @override
  VoiceEntryState build() => const VoiceEntryState();

  /// Start a voice entry session.
  Future<void> start() async {
    final service = ref.read(voiceEntryServiceProvider);
    state = state.copyWith(
      isListening: true,
      recognizedText: '',
      isFinal: false,
      parsed: null,
      error: null,
    );

    await service.startListening(
      onResult: (result) {
        state = state.copyWith(
          recognizedText: result.recognizedText,
          isFinal: result.isFinal,
          parsed: result.parsed,
        );
      },
      onComplete: () {
        state = state.copyWith(isListening: false);
      },
      onError: (error) {
        state = state.copyWith(
          recognizedText: 'Error: $error',
          isFinal: true,
          error: error.toString(),
        );
        state = state.copyWith(isListening: false);
      },
    );
  }

  /// Stop the current session.
  Future<void> stop() async {
    final service = ref.read(voiceEntryServiceProvider);
    await service.stopListening();
    if (!ref.mounted) return;
    state = state.copyWith(isListening: false);
  }

  /// Cancel the current session.
  Future<void> cancel() async {
    final service = ref.read(voiceEntryServiceProvider);
    if (ref.mounted) state = const VoiceEntryState();
    await service.cancelListening();
  }

  /// Reset state for a new session.
  void reset() {
    state = const VoiceEntryState();
  }
}

/// Provider for the voice entry controller.
final voiceEntryControllerProvider =
    NotifierProvider<VoiceEntryController, VoiceEntryState>(
        VoiceEntryController.new);
