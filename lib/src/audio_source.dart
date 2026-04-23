import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/src/enums.dart';
import 'package:flutter_soloud/src/exceptions/exceptions.dart';
import 'package:flutter_soloud/src/filters/filters.dart';
import 'package:flutter_soloud/src/metadata.dart';
import 'package:flutter_soloud/src/mixing_bus.dart';
import 'package:flutter_soloud/src/soloud.dart';
import 'package:flutter_soloud/src/sound_handle.dart';
import 'package:flutter_soloud/src/sound_hash.dart';
import 'package:http/http.dart' as http;

/// the type sent back to the user when a sound event occurs
typedef StreamSoundEvent = ({
  SoundEventType event,
  AudioSource sound,
  SoundHandle handle,
});

/// sound event types
enum SoundEventType {
  /// handle reached the end of playback
  handleIsNoMoreValid,

  /// the sound has been disposed
  soundDisposed,
}

/// A representation of an audio source: something that can be played.
///
/// Audio sources cannot be instantiated directly. The need to be loaded
/// (via something like `SoLoud.loadFile()`, for example).
/// Then they can be played once or several times.
/// Finally, the need to be disposed with something like
/// `SoLoud.disposeSound()` or `SoLoud.disposeAllSounds()`.
///
/// Audio sources are uniquely identified by their [soundHash], which is
/// what you pass to methods such as `SoLoud.play()`.
///
/// Playing a sound in this way creates a new sound _instance_. There can
/// be several instances of one audio source playing simultaneously.
/// You can access the currently playing instances' handles via [handles].
///
/// You can listen to the broadcast stream of [soundEvents].
///
/// Every [AudioSource] can have their own filters. You can add, remove and
/// query wether a filter is active with `addFilter()`,
/// `removeGlobalFilter()` and `isFilterActive()`, respectively. The effect must
/// be set before playing the sound and parameters can be changed after having
/// the a voice handle:
/// ```dart
///   final sound = await SoLoud.instance.loadAsset('...');
///   sound.addFilter(FilterType.echoFilter);
///   final handle = SoLoud.instance.play(sound, paused: true);
///   sound.setFilterParameter();
/// ```
class AudioSource {
  /// Constructs an instance of [AudioSource].
  @internal
  AudioSource(this.soundHash);

  /// The hash uniquely identifying this loaded sound.
  final SoundHash soundHash;

  /// Find the [AudioSource] which owns the given [handle].
  static AudioSource? findByHandle(SoundHandle handle) =>
      SoLoud.instance.findAudioSourceByHandle(handle);

  /// Load a new sound to be played once or multiple times later, from
  /// an asset.
  ///
  /// Provide the [key] of the asset to load (e.g. `assets/sound.mp3`).
  ///
  /// You can provide a custom [assetBundle]. By default, the [rootBundle]
  /// is used.
  ///
  /// Since SoLoud can only play from files, the asset will be copied to
  /// a temporary file, and that file will be used to load the sound.
  ///
  /// [autoDispose] if set to true, this source will be automatically disposed
  /// when all its handles have finished playing. There will be no need to call
  /// [dispose] manually.
  ///
  /// Throws a [FlutterError] if the asset is not found.
  ///
  /// Throws a [SoLoudTemporaryFolderFailedException] if there was a problem
  /// creating the temporary file that the asset will be copied to.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudFileLoadFailedException] if the file could not be loaded.
  ///
  /// Returns the new sound as [AudioSource].
  ///
  /// If the file is already loaded, this is a no-op (but a warning
  /// will be produced in the log).
  static Future<AudioSource> asset(
    String key, {
    LoadMode mode = LoadMode.memory,
    AssetBundle? assetBundle,
    bool autoDispose = false,
  }) => SoLoud.instance.loadAsset(
    key,
    mode: mode,
    assetBundle: assetBundle,
    autoDispose: autoDispose,
  );

  /// Load a new sound to be played once or multiple times later, from
  /// a network URL.
  ///
  /// Provide the [url] of the sound to load.
  ///
  /// Optionally, you can provide your own [httpClient]. This is a good idea
  /// if you're loading several files in a short span of time (such as
  /// on program startup). When no [httpClient] is provided,
  /// a new one will be created (and closed afterwards) for each call.
  ///
  /// Since SoLoud can only play from files, the downloaded data will be
  /// copied to a temporary file, and that file will be used to load the sound.
  ///
  /// [autoDispose] if set to true, this source will be automatically disposed
  /// when all its handles have finished playing. There will be no need to call
  /// [dispose] manually.
  ///
  /// Throws [FormatException] if the [url] is invalid.
  ///
  /// Throws [SoLoudNetworkStatusCodeException] if the request fails
  /// with a non-`200` status code.
  ///
  /// Throws a [SoLoudTemporaryFolderFailedException] if there was a problem
  /// creating the temporary file that the asset will be copied to.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudFileLoadFailedException] if the file could not be loaded.
  ///
  /// Returns the new sound as [AudioSource].
  ///
  /// If the file is already loaded, this is a no-op (but a warning
  /// will be produced in the log).
  static Future<AudioSource> url(
    String url, {
    LoadMode mode = LoadMode.memory,
    http.Client? httpClient,
    bool autoDispose = false,
  }) => SoLoud.instance.loadUrl(
    url,
    mode: mode,
    httpClient: httpClient,
    autoDispose: autoDispose,
  );

  /// Load a new waveform to be played once or multiple times later.
  ///
  /// Specify the type of the waveform (such as sine or square or saw)
  /// with [waveform].
  ///
  /// You must also specify if the waveform should be a [superWave],
  /// and what the superwave's [scale] and [detune] should be.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Returns the new sound as [AudioSource].
  static Future<AudioSource> waveform(
    WaveForm waveform,
    bool superWave,
    double scale,
    double detune,
  ) => SoLoud.instance.loadWaveform(waveform, superWave, scale, detune);

  /// Load a new sound to be played once or multiple times later, from
  /// a buffer. While [AudioSource.file] decompresses the audio file and loads it
  /// into memory, [AudioSource.mem] loads the audio data directly from the
  /// compressed file. The compressed data could be read from memory
  /// [LoadMode.memory] or from disk [LoadMode.disk].
  ///
  /// Provide a [path] of the file to be used as a reference to distinguis
  /// this [buffer].
  ///
  /// The [buffer] represents the bytes of a supported audio file (not
  /// RAW data).
  /// It could be also a simple WAV format sequence of manually generated bytes.
  ///
  /// When [mode] is [LoadMode.memory], the whole compressed bytes of the audio
  /// file is loaded into memory. Used to prevent gaps or lags
  /// when seeking/starting a sound (less CPU, more memory allocated).
  ///
  /// If [LoadMode.disk] is used instead, the audio data is loaded
  /// from the given file when needed (more CPU, less memory allocated).
  /// See the [seek] note problem when using [LoadMode.disk].
  /// The default is [LoadMode.memory].
  ///
  /// IMPORTANT: on Web [LoadMode.disk] is is overridden to [LoadMode.memory].
  /// This could cause UI freeze problems for long duration audio files so
  /// it is recommended to load them when the app starts.
  ///
  /// This is the only choice to load a file when using this plugin on the Web
  /// because browsers cannot read directly files from the loal storage.
  ///
  /// [autoDispose] if set to true, this source will be automatically disposed
  /// when all its handles have finished playing. There will be no need to call
  /// [dispose] manually.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  static Future<AudioSource> mem(
    String path,
    Uint8List buffer, {
    LoadMode mode = LoadMode.memory,
    bool autoDispose = false,
  }) => SoLoud.instance.loadMem(
    path,
    buffer,
    mode: mode,
    autoDispose: autoDispose,
  );

  /// Load a new sound to be played once or multiple times later, from
  /// the file system.
  /// NOTE: this is not available on Web. Use [AudioSource.mem] instead.
  ///
  /// Provide the complete [path] of the file to be played.
  ///
  /// When [mode] is [LoadMode.memory], the whole uncompressed RAW PCM
  /// audio is loaded into memory. Used to prevent gaps or lags
  /// when seeking/starting a sound (less CPU, more memory allocated).
  /// If [LoadMode.disk] is used instead, the audio data is loaded
  /// from the given file when needed (more CPU, less memory allocated).
  /// See the [seek] note problem when using [LoadMode.disk].
  ///
  /// The default is [LoadMode.memory].
  ///
  /// [autoDispose] if set to true, this source will be automatically disposed
  /// when all its handles have finished playing. There will be no need to call
  /// [dispose] manually.
  ///
  /// Returns the new sound as [AudioSource].
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudFileLoadFailedException] if the file could not be loaded.
  ///
  /// If the file is already loaded, this is a no-op (but a warning
  /// will be produced in the log).
  static Future<AudioSource> file(
    String path, {
    LoadMode mode = LoadMode.memory,
    bool autoDispose = false,
  }) => SoLoud.instance.loadFile(path, mode: mode, autoDispose: autoDispose);

  /// Create a new audio source from the given [textToSpeech].
  ///
  /// Returns the new sound as [AudioSource].
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  static AudioSource speechText(String textToSpeech) =>
      SoLoud.instance.speechText(textToSpeech);

  /// Set up an audio stream.
  ///
  /// [maxBufferSizeBytes] the max buffer size in **bytes**. When adding audio
  /// data using [addAudioDataStream] and this values is reached, the stream
  /// will be considered ended (likewise we called [setDataIsEnded]). This
  /// means that when playing it, it will stop at that point (if loop is
  /// not set). Note that the engine store floats internally, so even if you
  /// add data as `s8`, it will be converted to `f32` internally.
  /// Default is 100 MB (1024 * 1024 * 100).
  ///
  /// [maxBufferSizeDuration] same as [maxBufferSizeBytes] but the size is
  /// calculated based on the [sampleRate] and [channels] parameters.
  /// <br/>**Note:** these parameters don't allocate any memory, but it is just
  /// a limitation on the amount of data that can be added.
  ///
  /// [bufferingType] enum to choose how the buffering will work while playing
  /// the stream. Using [BufferingType.preserved] will preserve the data already
  /// in the buffer while playing it and adding new data.
  /// Using [BufferingType.released] the buffer will free the memory of the
  /// already played data. With this type only one instance (handle) of the
  /// stream can be played at the same time. When it ends, the [AudioSource]
  /// is empty and manually disposed.
  ///
  /// [bufferingTimeNeeds] the buffering time needed in seconds. If a handle
  /// reaches the current buffer length, it will start to buffer pausing it and
  /// waiting until the buffer will have enough data to cover this time.
  /// <br/>**Note:** when using [BufferingType.released], the position of the
  /// stream is always 0: [getPosition] will always return 0.
  ///
  /// [sampleRate] the sample rate. Usually is 22050 or 44100 (CD quality).
  /// When using [format] as `opus`, the sample rate can be 48000, 24000,
  /// 16000, 12000 or 8000. Whatever the sample rate of the incoming data is,
  /// it will be resampled to this value. So, if you are adding Opus data at
  /// 48 KHz, and you set this to 24000, the data will be resampled to 24 KHz.
  ///
  /// [channels] enum to choose the number of channels. The `opus` format
  /// supports only mono and stereo.
  ///
  /// [format] Audio data format. Options: `f32le`, `s8`, `s16le`, `s32le`, or
  /// `auto` (OGG/Opus, OGG/Vorbis, or MP3 formats are automatically detected).
  /// <br/>**Note:** the `auto` autodetect MP3 and Ogg container with Opus
  /// or Vorbis. With this format, the samplerate and channels parameters
  /// are ignored.
  ///
  /// [onBuffering] a callback that is called when starting to buffer
  /// (isBuffering = true) and when the buffering is done (isBuffering = false).
  /// The callback is called with the `handle` which triggered the event and
  /// the `time` in seconds.
  ///
  /// [onMetadata] Callback triggered when starting to add audio data or when
  /// metadata changes while streaming. It returns a `[AudioMetadata] object.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  static AudioSource setBufferStream({
    int? maxBufferSizeBytes,
    Duration? maxBufferSizeDuration,
    BufferingType bufferingType = BufferingType.preserved,
    double bufferingTimeNeeds = 2, // 2 seconds of data needed to un-pause
    int sampleRate = 24000,
    Channels channels = Channels.mono,
    BufferType format = BufferType.s16le,
    void Function(bool isBuffering, int handle, double time)? onBuffering,
    void Function(AudioMetadata)? onMetadata,
  }) => SoLoud.instance.setBufferStream(
    maxBufferSizeBytes: maxBufferSizeBytes,
    maxBufferSizeDuration: maxBufferSizeDuration,
    bufferingType: bufferingType,
    bufferingTimeNeeds: bufferingTimeNeeds,
    sampleRate: sampleRate,
    channels: channels,
    format: format,
    onBuffering: onBuffering,
    onMetadata: onMetadata,
  );

  /// A simpler way to process the loading of the sound and then play it.
  ///
  /// Provide either [asset], [file], or [url] (assert only one of these 3).
  /// Depending on the parameter given, the relative `load*` method is called
  /// with their `autoDispose` parameter set to true.
  ///
  /// The difference between this method and calling `load*` and then
  /// `play` is that this method will start playing the sound as soon as it
  /// will take to load it. This means that there will be a lag between
  /// the call to this method and the actual start of the sound.
  ///
  /// By default, the [mode] parameter is set to [LoadMode.disk] to speedup
  /// the loading process and to have web compatibility.
  ///
  /// See [play] for more information about the parameters.
  ///
  /// Returns the [AudioSource] for the playing source.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  static Future<AudioSource> playSource({
    String? asset,
    String? file,
    String? url,
    LoadMode mode = LoadMode.disk,
    int busId = 0,
    double volume = 1,
    double pan = 0,
    bool paused = false,
    bool looping = false,
    Duration loopingStartAt = Duration.zero,
  }) => SoLoud.instance.playSource(
    asset: asset,
    file: file,
    url: url,
    mode: mode,
    busId: busId,
    volume: volume,
    pan: pan,
    paused: paused,
    looping: looping,
    loopingStartAt: loopingStartAt,
  );

  /// The handles of currently playing instances of this sound.
  ///
  /// A sound (expressed as [AudioSource]) can be loaded once, but then
  /// played multiple times. It's even possible to play several instances
  /// of the sound simultaneously.
  ///
  /// Each time you `SoLoud.play()` a sound, you get back a [SoundHandle],
  /// and that same handle will be added to this [handles] set.
  /// When the sound finishes playing, its handle will be removed from this set.
  ///
  /// This set is unmodifiable.
  late final UnmodifiableSetView<SoundHandle> handles = UnmodifiableSetView(
    handlesInternal,
  );

  /// The [internal] backing of [handles]/ Use [handles] from outside
  /// the package.
  ///
  /// If you are removing a handle from this set, remember to check whether
  /// this was the last one (`handles.isEmpty`). If so, you should
  /// add an event to [allInstancesFinishedController].
  @internal
  final Set<SoundHandle> handlesInternal = {};

  /// Get the length of this audio source.
  ///
  /// Returns the length as a [Duration].
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  Duration getLength() => SoLoud.instance.getLength(this);

  /// Returns the number of concurrent sounds that are playing this audio
  /// source.
  ///
  /// See also:
  ///
  ///  *  [getMaxActiveVoiceCount] gets the current maximum active voice count.
  ///  *  [setMaxActiveVoiceCount] sets the current maximum active voice count.
  ///  *  [getActiveVoiceCount] concurrent sounds that are playing.
  ///  *  [getVoiceCount] the number of voices currently playing.
  /// specific audio source.
  int countAudioSource() => SoLoud.instance.countAudioSource(this);

  /// Backing controller for [soundEvents].
  @internal
  late final StreamController<StreamSoundEvent> soundEventsController =
      StreamController.broadcast();

  /// the user can listen when a sound ends
  Stream<StreamSoundEvent> get soundEvents => soundEventsController.stream;

  /// Backing controller for [allInstancesFinished].
  @internal
  late final StreamController<void> allInstancesFinishedController =
      StreamController.broadcast();

  /// A stream that adds an event every time the number of concurrently
  /// playing instances of this [AudioSource] reaches zero.
  ///
  /// This can be used to await times when an audio source can be safely
  /// disposed. For example:
  ///
  /// ```dart
  /// final source = soloud.loadAsset('...');
  /// // Wait for the first time all the instances of the sound are finished
  /// // (finished playing or were stopped with soloud.stop()).
  /// source.allInstancesFinished.first.then(
  ///   // Dispose of the sound.
  ///   (_) => soloud.disposeSound(source))
  /// );
  /// soloud.play(source);
  /// ```
  Stream<void> get allInstancesFinished =>
      allInstancesFinishedController.stream;

  /// This can be used to access all the available filter functionalities
  /// for this [AudioSource].
  ///
  /// **IMPORTANT**: filters for individual sounds are not supported on the
  /// web platform.
  ///
  /// **IMPORTANT**: the filter must be added before playing. Only voice handles
  /// played after adding a filter will play with the filter chosen:
  ///
  /// **IMPORTANT**: freeverb supports only 2 channels. So using freeverb as
  /// global filter, the engine should be inited using the default 2 channels
  /// and when using it as sound filter the sound must be with 2 channels.
  ///
  /// ```dart
  /// AudioSource sound = await SoLoud.instance.loadAsset(...);
  /// /// activate the filter.
  /// sound.filters.pitchShiftFilter.activate();
  /// /// start playing it.
  /// soundHandle = await SoLoud.instance.play(sound, looping: true);
  /// /// deactivate it.
  /// sound.filters.pitchShiftFilter.deactivate();
  /// ```
  ///
  /// It's possible to get and set filter parameters:
  /// ```dart
  /// /// Set
  /// sound.filters.pitchShiftFilter.wet(soundHandle: soundHandle).value = 0.6;
  /// /// Get
  /// final shiftValue = sound.filters.pitchShiftFilter.wet(
  ///   soundHandle: soundHandle,
  /// ).value;
  /// ```
  /// or fade/oscillate a parameter:
  /// ```dart
  /// /// Fade
  /// sound.filters.pitchShiftFilter.shift(soundHandle: soundHandle)
  ///     .fadeFilterParameter(
  ///       to: 3,
  ///       time: const Duration(milliseconds: 2500),
  ///     );
  /// /// Oscillate
  /// sound.filters.pitchShiftFilter.shift(soundHandle: soundHandle)
  ///     .oscillateFilterParameter(
  ///       from: 0.4,
  ///       to: 1.8,
  ///       time: const Duration(milliseconds: 2500),
  ///     );
  /// ```
  ///
  /// It's possible to query filter parameters:
  /// ```dart
  /// final shiftParams = sound.filters.pitchShiftFilter.queryShift;
  /// ```
  ///
  /// Now with "shiftParams" you have access to:
  /// - `toString()` gives the "human readable" parameter name.
  /// - `min` which represent the "shift" minimum accepted value.
  /// - `max` which represent the "shift" maximum accepted value.
  /// - `def` which represent the "shift" default value.
  ///
  late final filters = FiltersSingle(soundHash: soundHash);

  /// Wheter the sound should be disposed when all instances are finished.
  ///
  /// If true, the sound will be disposed when all instances are finished.
  ///
  /// ```dart
  /// AudioSource sound = await SoLoud.instance.loadAsset(...);
  /// sound.autoDispose = true;
  ///
  /// // or just
  /// AudioSource sound =
  ///     await SoLoud.instance.loadAsset(..., autoDispose: true);
  /// ```
  bool autoDispose = false;

  /// Stops all handles of this source, and reclaims memory.
  ///
  /// After an audio source has been disposed in this way,
  /// do not attempt to play it.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  Future<void> dispose() => SoLoud.instance.disposeSource(this);

  /// Resets the buffer of the data stream.
  ///
  /// It happens that when playing a stream, maybe from the web, it is needed
  /// to change it to another source. The player continues to play the already
  /// added audio data to the buffer. This method can be used to reset the
  /// buffer and start with the new audio data.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudSoundHashNotFoundDartException] if this sound is not found.
  void resetBufferStream() => SoLoud.instance.resetBufferStream(this);

  /// Get the current stream time consumed in seconds of this sound of
  /// type [BufferingType.released]. Since the position of this kind of stream
  /// is always 0, this method is useful to know the time already played.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudSoundHashNotFoundDartException] if this sound is not found.
  ///
  /// Throws a cpp error if this sound is not a buffer stream
  /// of type [BufferingType.released].
  Duration getStreamTimeConsumed() =>
      SoLoud.instance.getStreamTimeConsumed(this);

  /// Set the icy metadata integer value. Must be set once before calling
  /// the first time [addAudioDataStream] to be able to get MP3 or OGG Flac
  /// metadata of a stream.
  ///
  /// **Note:** this function is only needed for MP3 and Flac streams. It must
  /// be called before calling [addAudioDataStream] to be able to get the
  /// metadata of a stream. It will set the `icy-metaint` got in the returned
  /// headers of the connection.
  /// When adding data, for example from an online stream, the request
  /// must contain the `icy-metaint` header:
  /// ```dart
  ///   http.StreamedResponse? currentStream;
  ///   http.Client? client = http.Client();
  ///   request.headers.addAll({'Icy-MetaData': '1'});
  ///   currentStream = await client!.send(request);
  /// ```
  /// When the first chunk of data has been received, the `icy-metaint`
  /// value can be read as follows:
  /// ```dart
  /// bool mp3IcyMetaIntSent = false;
  /// currentStream!.stream.listen(
  ///   (data) {
  ///     if (!mp3IcyMetaIntSent) {
  ///         mp3IcyMetaIntSent = true;
  ///         // set it when receiving the first audio chunk
  ///         SoLoud.instance.setMp3BufferIcyMetaInt(
  ///             sound,
  ///             int.parse(currentStream!.headers['icy-metaint'] ?? '0'),
  ///         );
  ///     }
  ///     ...
  ///   ```
  ///
  /// [icyMetaInt] the icy metadata integer value. Default is 16000 which
  /// is the most used value.
  ///
  /// An online radio example is included in
  /// `example/lib/buffer_stream/web_radio.dart`.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  void setBufferIcyMetaInt(int icyMetaInt) =>
      SoLoud.instance.setBufferIcyMetaInt(this, icyMetaInt);

  /// Add PCM audio data to the stream.
  ///
  /// This method can be called within an `Isolate` making it possible
  /// to create PCM data and send them to the buffer without frezing
  /// the main thread.
  /// When finishing to add data to the stream, call [setDataIsEnded].
  ///
  /// [audioChunk] the audio data to add. This is of `Uint8List` type, so if
  /// you want to add any other typed data like `Float32List`, 'Int32List',
  /// 'Int16List' etc, you will have to convert it to `Uint8List`:
  /// `[yourTypedData*List].buffer.asUint8List()`.
  ///
  /// **Example**: compute PCM audio inside an `Isolate` returning the new
  /// `AudioSource`.
  /// ```dart
  /// // This is a global function or a static member of a class.
  /// @pragma('vm:entry-point')
  /// Future<AudioSource> computePCM(void args) async {
  ///   final pcmBuffer = Uint8List(1024 * 1024); // 1 MB in bytes
  ///   final pcmAudio = SoLoud.instance.setBufferStream(
  ///     maxBufferSize: 1024 * 1024, // 1 MB in bytes
  ///     format: BufferPcmType.s8, // signed 8 bits
  ///   );
  ///   for (var i = 0; i < pcmBuffer.length; i++) {
  ///     // Compose your PCM data here.
  ///     pcmBuffer[i] = Random().nextInt(256) - 128;
  ///   }
  ///
  ///   /// Add the PCM data to the audio stream.
  ///   SoLoud.instance
  ///       .addAudioDataStream(pcmAudio, pcmBuffer.buffer.asUint8List());
  ///
  ///   /// Mark the end of the PCM data.
  ///   SoLoud.instance.setDataIsEnded(pcmAudio);
  ///
  ///   return pcmAudio;
  /// }
  ///
  /// /// A method inside a class to call the `computePCM` function.
  /// Future<void> generate() async {
  ///   /// Generate PCM data inside an Isolate.
  ///   final myNewGeneratedAudio = await compute(computePCM, '');
  /// }
  /// ```
  /// An example is also included in `example/lib/buffer_stream/generate.dart`.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudPcmBufferFullCppException] if trying to add data and the
  /// buffer is full.
  ///
  /// Throws [SoLoudHashIsNotABufferStreamCppException] if this source is not a
  /// buffer stream.
  ///
  /// Throws [SoLoudStreamEndedAlreadyCppException] if trying to add PCM data
  /// but the stream is marked to be ended already, by the user or when the
  /// stream reached its maximum capacity, in this case the stream is
  /// automatically marked to be ended.
  ///
  /// Thows [SoLoudOutOfMemoryException] if the buffer is out of OS memory or
  /// the given `maxBufferSize` of the `setBufferStream` call is too small.
  ///
  /// Throws [SoLoudXiphLibsNotAvailableException] if the Ogg, Opus and
  /// Vorbis libraries are not linked and trying to add audio data in those
  /// formats. Probably you need to unset NO_XIPH_LIBS environment
  /// variable. Ref:
  /// https://docs.page/alnitak/flutter_soloud_docs/get_started/no_xiph_libs
  void addAudioDataStream(Uint8List audioChunk) =>
      SoLoud.instance.addAudioDataStream(this, audioChunk);

  /// Set the end of the data stream.
  ///
  /// Calling this method is mandatory to be sure the engine knows when the
  /// stream is ended and all the data has been added and decoded.
  ///
  /// Marking the stream as ended allows the engine to handle the stop event
  /// when the end of the data stream is reached, or to loop the audio if
  /// looping is enabled.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudSoundHashNotFoundDartException] if this sound is not found.
  void setDataIsEnded() => SoLoud.instance.setDataIsEnded(this);

  /// Get the current buffer size in bytes of this sound.
  ///
  /// **NOTE**: the returned value is in bytes and since by default uses floats,
  /// the returned value should be divided by 4 and by the number of channels
  /// to have the number of samples.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudSoundHashNotFoundDartException] if this sound is not found.
  int getBufferSize() => SoLoud.instance.getBufferSize(this);

  /// Set a waveform type to the given sound: see [WaveForm] enum.
  ///
  /// Provide the new [newWaveform].
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  void setWaveform(WaveForm newWaveform) =>
      SoLoud.instance.setWaveform(this, newWaveform);

  /// If this sound is a `superWave` you can change the scale at runtime.
  ///
  /// Provide the new [newScale].
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  void setWaveformScale(double newScale) =>
      SoLoud.instance.setWaveformScale(this, newScale);

  /// If this sound is a `superWave` you can change the detune at runtime.
  ///
  /// Provide the new [newDetune].
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  void setWaveformDetune(double newDetune) =>
      SoLoud.instance.setWaveformDetune(this, newDetune);

  /// Set the frequency of the given waveform sound.
  ///
  /// Provide the new [newFrequency].
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  void setWaveformFreq(double newFrequency) =>
      SoLoud.instance.setWaveformFreq(this, newFrequency);

  /// Set the given waveform sound's super wave flag.
  ///
  /// Provide the new [superwave] value.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  void setWaveformSuperWave(bool superwave) =>
      SoLoud.instance.setWaveformSuperWave(this, superwave);

  /// Play this already-loaded sound. Creates a new playing instance of the
  /// sound, and returns its [SoundHandle].
  ///
  /// [busId] is the bus on which to play the sound. By default it is 0,
  /// which means the sound will be played on the default player engine. If
  /// a mixing bus has already been created, you can provide its [busId] to
  /// play the sound on that bus or you can use the comfy [Bus.play] method.
  /// See [Bus] for more information.
  ///
  /// You can provide the [volume], where `1.0` is full volume and `0.0`
  /// is silent. Defaults to `1.0`.
  ///
  /// You can provide [pan] for the sound, with `0.0` centered,
  /// `-1.0` fully left, and `1.0` fully right. Defaults to `0.0`.
  ///
  /// Set [paused] to `true` if you want the new sound instance to
  /// start paused. This is helpful if you want to change some attributes
  /// of the sound instance before you play it. For example, you could
  /// call [setRelativePlaySpeed] or [setProtectVoice] on the sound before
  /// un-pausing it.
  ///
  /// To play a looping sound, set [looping] to `true`. You can also
  /// define the region to loop by setting [loopingStartAt]
  /// (which defaults to the beginning of the sound otherwise).
  /// There is no way to set the end of the looping region — it will
  /// always be the end of this sound.
  ///
  /// Returns the [SoundHandle] of the new sound instance.
  ///
  /// **NOTE**: by default, the maximum number of sounds you can play is 16 and
  /// it can be changed with [SoLoud.setMaxActiveVoiceCount]. If this limit is
  /// reached and other instances of the same sound are played, the oldest one
  /// will be stopped to make room to play the new sound. If there are no
  /// instances of the sound and the max limit is reached, a warning will be
  /// printed and the sound will not play.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudBufferStreamCanBePlayedOnlyOnceCppException] if we try to
  /// play a BufferStream using `release` buffer type more than once.
  ///
  /// Throws [SoLoudSoundHashNotFoundDartException] if this source is not found.
  SoundHandle play({
    int busId = 0,
    double volume = 1,
    double pan = 0,
    bool paused = false,
    bool looping = false,
    Duration loopingStartAt = Duration.zero,
  }) => SoLoud.instance.play(
    this,
    busId: busId,
    volume: volume,
    pan: pan,
    paused: paused,
    looping: looping,
    loopingStartAt: loopingStartAt,
  );

  /// This function is the 3D version of the [play] call.
  ///
  /// The coordinate system is right handed.
  ///
  /// ```text
  ///           Y
  ///           ^
  ///           |
  ///           |
  ///           |
  ///           --------> X
  ///          /
  ///         /
  ///        Z
  /// ```
  ///
  /// The listener position is `(0, 0, 0)` by default but can be changed
  /// with [SoLoud.set3dListenerParameters].
  ///
  /// The parameters [posX], [posY] and [posZ] are the audio source's
  /// position coordinates.
  ///
  /// The parameters [velX], [velY] and [velZ] are the audio source's velocity.
  /// Defaults to `(0, 0, 0)`.
  ///
  /// [busId] is the bus on which to play the sound. By default it is 0,
  /// which means the sound will be played on the default player engine. If
  /// a mixing bus has already been created, you can provide its [busId] to
  /// play the sound on that bus or you can use the comfy [Bus.play] method.
  /// See [Bus] for more information.
  ///
  /// The rest of the parameters are equivalent to the non-3D version of this
  /// method ([play]).
  ///
  /// Returns the [SoundHandle] of this new sound.
  ///
  /// **NOTE**: by default, the maximum number of sounds you can play is 16 and
  /// it can be changed with [SoLoud.setMaxActiveVoiceCount]. If this limit is
  /// reached and other instances of the same sound are played, the oldest one
  /// will be stopped to make room to play the new sound. If there are no
  /// instances of the sound and the max limit is reached, a warning will be
  /// printed and the sound will not play.
  ///
  /// Throws [SoLoudNotInitializedException] if the engine is not initialized.
  ///
  /// Throws [SoLoudBufferStreamCanBePlayedOnlyOnceCppException] if we try to
  /// play a BufferStream using `release` buffer type more than once.
  SoundHandle play3d(
    double posX,
    double posY,
    double posZ, {
    double velX = 0,
    double velY = 0,
    double velZ = 0,
    int busId = 0,
    double volume = 1,
    bool paused = false,
    bool looping = false,
    Duration loopingStartAt = Duration.zero,
  }) => SoLoud.instance.play3d(
    this,
    posX,
    posY,
    posZ,
    velX: velX,
    velY: velY,
    velZ: velZ,
    busId: busId,
    volume: volume,
    paused: paused,
    looping: looping,
    loopingStartAt: loopingStartAt,
  );

  @override
  String toString() {
    return 'soundHash: $soundHash has ${handles.length} active handles';
  }
}
