/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

// node tests/host/RecorderModels.test.cjs <SDK ets-loader/node_modules/typescript/lib/typescript.js>
// 只验证纯计算和文件接口调用顺序，不代替ArkUI、文件选择器或真机编码验证。
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(path.resolve(process.argv[2]));
const BUFFER_RECORDING_MIN_API = 23;
const LEGACY_RECORDER_FIELD_COUNT = 25;
const FULL_HD_HEIGHT = 1080;
const sourceRoot = path.resolve(__dirname, '../../entry/src/main/ets');
const cache = new Map();
let playbackState = 0;
let recordingActive = false;
let destinations = ['file://saved'];
let names = [];
let stats = new Map();
let texts = new Map();
let calls = [];
let copyFails = false;
let compressFails = false;
let onPicker = () => {};
let onUnlink = () => {};
let freeBytes = 1024 * 1024 * 1024;
const preferenceValues = new Map();
let failPreferenceWrite = false;
let failPreferenceOpen = false;
let failPlaybackAssetLookup = false;
let failPlaybackResultClose = false;
const playbackUriAccessEvents = [];
let diagnosticTick;
const mocks = {
  '@kit.ArkData': { dataSharePredicates: { DataSharePredicates: class {
    equalTo(key, value) { this.key = key; this.value = value; playbackUriAccessEvents.push('query:' + key + ':' + value); }
  } }, preferences: {
    getPreferences: async () => {
      if (failPreferenceOpen) { throw new Error('preferences unavailable'); }
      return {
        get: async (key, fallback) => preferenceValues.get(key) ?? fallback,
        put: async (key, value) => {
          if (failPreferenceWrite) { throw new Error('write failed'); }
          preferenceValues.set(key, value.slice());
        },
        flush: async () => {}
      };
    }
  } },
  '@kit.CameraKit': { camera: { CameraFormat: { CAMERA_FORMAT_YUV_420_SP: 1003 } } },
  'libplayer.so': { default: { getState: () => playbackState, PlayerState: { IDLE: 0 } } },
  'librecorder.so': { default: { getDiagnostics: () => ({ active: recordingActive }) } },
  '@kit.CoreFileKit': {
    fileShare: {
      OperationMode: { READ_MODE: 1 },
      persistPermission: async (policies) => { playbackUriAccessEvents.push('persist:' + policies[0].uri); },
      checkPersistentPermission: async (policies) => {
        playbackUriAccessEvents.push('check:' + policies[0].uri); return [true];
      },
      activatePermission: async (policies) => { playbackUriAccessEvents.push('activate:' + policies[0].uri); }
    },
    picker: {
      DocumentSaveOptions: class {},
      DocumentViewPicker: class {
        async save() { onPicker(); return destinations; }
      }
    },
    statfs: { getFreeSize: async () => freeBytes },
    fileIo: {
      OpenMode: { READ_ONLY: 1, WRITE_ONLY: 2, TRUNC: 4 },
      listFile: async () => names,
      stat: async (file) => {
        if (!stats.has(file)) { throw new Error('file removed'); }
        return { size: stats.get(file), mtime: 10, isFile: () => true };
      },
      lstat: async (file) => {
        if (!stats.has(file)) { throw new Error('file removed'); }
        return { size: stats.get(file), mtime: 10, isFile: () => true, isSymbolicLink: () => false };
      },
      readText: async (file) => texts.get(file) || '',
      open: async (file) => { calls.push('open:' + file); return { fd: file }; },
      close: async (file) => { calls.push('close:' + file.fd); },
      unlink: async (file) => { onUnlink(); calls.push('unlink:' + file); },
      copyFile: async () => {
        calls.push('copy');
        if (copyFails) { throw new Error('copy failed'); }
      }
    }
  },
  '@kit.MediaLibraryKit': { photoAccessHelper: {
    PhotoKeys: { URI: 'uri' },
    getPhotoAccessHelper: () => ({ getAssets: async (options) => {
      playbackUriAccessEvents.push('getAssets:' + options.predicates.value);
      if (failPlaybackAssetLookup) { throw new Error('media permission unavailable'); }
      return {
      getFirstObject: async () => ({ uri: 'file://media/video' }),
      close: () => { calls.push('photo.close'); if (failPlaybackResultClose) { throw new Error('close failed'); } }
      };
    }, release: async () => { calls.push('photo.release'); } })
  } },
  '@kit.BasicServicesKit': {
    systemDateTime: { TimeType: { STARTUP: 0 }, getUptime: () => 1000 },
    deviceInfo: { sdkApiVersion: 26 },
    zlib: {
      CompressLevel: { COMPRESS_LEVEL_NO_COMPRESSION: 0 },
      compressFiles: async (files, archive, options) => {
        calls.push('zip:' + files.length + ':' + options.level);
        if (compressFails) { throw new Error('archive failed'); }
      }
    }
  }
};

function load(file) {
  if (cache.has(file)) { return cache.get(file).exports; }
  const module = { exports: {} };
  cache.set(file, module);
  const compiled = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    fileName: file.replace(/\.ets$/, '.ts'),
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020, experimentalDecorators: true }
  });
  vm.runInNewContext(compiled.outputText, {
    module, exports: module.exports, Observed: (target) => target, Date, canIUse: () => true,
    setTimeout, clearTimeout,
    setInterval: (callback) => { diagnosticTick = callback; return 1; },
    clearInterval: () => { diagnosticTick = undefined; },
    $r: (name) => ({ id: name }),
    require: (name) => {
      if (mocks[name]) { return mocks[name]; }
      if (name === '@kit.LocalizationKit') { return {}; }
      if (name === '@kit.ArkTS') {
        return { util: { TextEncoder: class { encodeInto(text) { return new Uint8Array(Buffer.from(text)); } } } };
      }
      if (name === '@kit.ArkGraphics2D') { return { colorSpaceManager: {} }; }
      if (name === '@kit.MediaKit') { return { media: {} }; }
      if (name === './Logger' || name === './utils/Logger' || name === '../common/utils/Logger') {
        return { default: { error: () => {}, warn: () => {} } };
      }
      if (name.startsWith('.')) { return load(path.resolve(path.dirname(file), name + '.ets')); }
      throw new Error('Unexpected dependency: ' + name);
    }
  }, { filename: file });
  return module.exports;
}

const { LocalizedText } = load(path.join(sourceRoot, 'common/LocalizedText.ets'));
const strings = new Map(JSON.parse(fs.readFileSync(path.join(sourceRoot, '../resources/zh_CN/element/string.json'),
  'utf8')).string.map((entry) => [entry.name, entry.value]));
LocalizedText.bind({ getStringSync: (id, ...args) => {
  const key = id.replace('app.string.', '');
  assert(strings.has(key), 'Missing string resource: ' + key);
  return strings.get(key).replace(/%(\d+)\$s/g, (_, index) => String(args[Number(index) - 1]));
} });

const { RecorderPreprocessModel } = load(path.join(sourceRoot, 'model/RecorderPreprocessModel.ets'));
const { CameraDataModel } = load(path.join(sourceRoot, 'model/CameraDataModel.ets'));
const { DumpFilesModel } = load(path.join(sourceRoot, 'model/DumpFilesModel.ets'));
const { UserConfiguration } = load(path.join(sourceRoot, 'model/UserConfiguration.ets'));
const { ConfigurationStore } = load(path.join(sourceRoot, 'model/ConfigurationStore.ets'));
const { PlayerSettingsModel } = load(path.join(sourceRoot, 'model/PlayerSettingsModel.ets'));
const { PlaybackHistoryModel } = load(path.join(sourceRoot, 'model/PlaybackHistoryModel.ets'));
const { PlayerSettingsDraft, RecorderSettingsDraft } = load(path.join(sourceRoot, 'model/SettingsDraftModels.ets'));
const { DumpPolicyModel } = load(path.join(sourceRoot, 'model/DumpPolicyModel.ets'));
const { ConfigurationFeedback } = load(path.join(sourceRoot, 'model/ConfigurationFeedback.ets'));
const { MediaFileActivity } = load(path.join(sourceRoot, 'model/MediaFileActivity.ets'));
const { RecorderLiveDiagnosticsModel } = load(path.join(sourceRoot, 'model/RecorderLiveDiagnosticsModel.ets'));

function testLiveDiagnostics() {
  const timing = { count: 0, averageMs: 0, p95Ms: 0, maximumMs: 0 };
  const stream = {
    frames: 100, bytes: 2000, framesPerSecond: 30, bitrate: 20000000,
    recentFps: 30, recentBitrate: 10000000, expectedFps: 30, targetBitrate: 10000000,
    outputIdleMs: 20, longestGapMs: 50, ptsRegressions: 0,
    keyFrames: 2, lastKeyFramePtsUs: 1000000, keyFrameIntervalMs: 1000, keyFrameRequests: 1,
    keyFrameRequest: 'observed', keyFrameWaitMs: 40, parameterAccepted: 2, parameterRejected: 1,
    queueWait: timing, muxerWrite: timing,
    dumpWrite: timing, bufferHold: timing, fileBytes: -1, freeBytes: -1, fileBytesPerSecond: -1,
    dumpBytes: 0, dumpState: 'disabled', requestedConfiguration: 'requested', codecDescription: 'codec',
    codecWidth: 0, codecHeight: 0, codecFps: 0, codecBitrate: 0
  };
  const detail = RecorderLiveDiagnosticsModel.details(stream, 'Primary');
  assert.match(detail, /近 1 秒: 30.0 fps \/ 10.00 Mbit\/s/);
  assert.match(detail, /全程平均: 30.0 fps \/ 20.00 Mbit\/s/);
  assert.match(detail, /短时码率相对目标偏差: 0.0%/);
  assert.match(detail, /容器文件: 未提供/);
  assert.match(detail, /返回尺寸（非码流解析）: 未提供/);
  assert.match(detail, /请求后检测到关键帧/);
  assert.match(detail, /码流尺寸 \/ HDR：未解析确认/);
  assert.equal(RecorderLiveDiagnosticsModel.warnings(stream, true), '');
  stream.recentFps = 10;
  assert.match(RecorderLiveDiagnosticsModel.warnings(stream, true), /不等同于编码器丢帧/);
  stream.outputIdleMs = 1200;
  stream.freeBytes = 100 * 1048576;
  assert.match(RecorderLiveDiagnosticsModel.warnings(stream, true), /暂未收到新的视频输出/);
  assert.match(RecorderLiveDiagnosticsModel.warnings(stream, true), /存储空间偏低/);
  assert.equal(RecorderLiveDiagnosticsModel.warnings(stream, false), '');
  stream.targetBitrate = 0;
  assert.match(RecorderLiveDiagnosticsModel.details(stream, 'Primary'), /已接受目标: 未提供/);
  const diagnostics = { primary: stream, secondary: stream, failure: { stage: '', code: 0, message: '' } };
  diagnostics.audio = { capturedFrames: 480, pendingPcmMs: 10, outputFrames: 1, recentBitrate: 128000,
    outputIdleMs: 5, firstPtsUs: 0, lastPtsUs: 1000, primaryFirstPtsUs: 0, primaryLastPtsUs: 1000,
    secondaryFirstPtsUs: 0, secondaryLastPtsUs: 1000, primaryWriteFailures: 0, secondaryWriteFailures: 0,
    primaryMuxer: timing, secondaryMuxer: timing, capturePeak: 0.256 };
  assert.match(RecorderLiveDiagnosticsModel.report(diagnostics, true), /采集电平: 26 %/);
  assert.doesNotMatch(RecorderLiveDiagnosticsModel.report(diagnostics, true), /未检测到声音/);
  diagnostics.audio.capturePeak = 0.004;
  assert.match(RecorderLiveDiagnosticsModel.report(diagnostics, true), /采集电平: 0 % · 当前未检测到声音/);
  assert.match(RecorderLiveDiagnosticsModel.report(diagnostics, true), /副路/);
  stream.frames = 0;
  assert.doesNotMatch(RecorderLiveDiagnosticsModel.report(diagnostics, false), /副路/);
  console.info('Live recording diagnostics: sources, target comparison, unknowns, warnings, and dual reports passed');
}

async function testConfiguration() {
  const player = new PlayerSettingsModel();
  assert.equal(player.resumeLastPosition, false);
  player.resumeLastPosition = true;
  const camera = new CameraDataModel();
  camera.outputfd = 37;
  player.audioTrackIndex = 8;
  player.videoDecoderRunMode = 1;
  player.enableVideoDump = true;
  camera.enableDualOutput = true;
  camera.cropPercent = 90;
  camera.segmentSeconds = 180;
  camera.segmentMiB = 512;
  DumpPolicyModel.maxMiB = 0;
  const snapshot = UserConfiguration.capture(player, camera);
  const restoredPlayer = new PlayerSettingsModel();
  const restoredCamera = new CameraDataModel();
  UserConfiguration.restore(snapshot, restoredPlayer, restoredCamera);
  assert.equal(restoredPlayer.videoDecoderRunMode, 1);
  assert.equal(restoredPlayer.enableVideoDump, true);
  assert.equal(restoredPlayer.audioTrackIndex, -1);
  assert.equal(restoredPlayer.resumeLastPosition, true);
  assert.equal(restoredCamera.outputfd, -1);
  assert.equal(restoredCamera.enableDualOutput, true);
  assert.equal(restoredCamera.cropPercent, 90);
  assert.equal(restoredCamera.segmentSeconds, 180);
  assert.equal(restoredCamera.segmentMiB, 512);
  const legacy = { ...snapshot, recorder: snapshot.recorder.slice(0, 23) };
  const oldCamera = new CameraDataModel();
  UserConfiguration.restore(legacy, new PlayerSettingsModel(), oldCamera);
  assert.equal(oldCamera.segmentSeconds, 0);
  assert.equal(oldCamera.segmentMiB, 0);
  const legacyPlayer = new PlayerSettingsModel();
  legacyPlayer.resumeLastPosition = true;
  UserConfiguration.restore({ ...snapshot, player: snapshot.player.slice(0, 11) }, legacyPlayer, oldCamera);
  assert.equal(legacyPlayer.resumeLastPosition, false, 'Legacy settings default resume to off');
  assert.equal(legacyPlayer.videoDecoderRunMode, 1, 'Legacy playback settings still restore');
  const invalidPlayer = new PlayerSettingsModel();
  invalidPlayer.audioVolume = 37;
  UserConfiguration.restore({ ...snapshot, player: snapshot.player.slice(0, 11).concat(2) },
    invalidPlayer, oldCamera);
  assert.equal(invalidPlayer.audioVolume, 37, 'Invalid resume flag rejects the player snapshot');
  assert.equal(invalidPlayer.resumeLastPosition, false);
  assert.equal(DumpPolicyModel.maxMiB, 0);
  const bad = { player: [NaN], recorder: [1], dump: [-1, 999] };
  UserConfiguration.restore(bad, restoredPlayer, restoredCamera);
  assert.equal(restoredCamera.cropPercent, 90);
  assert.equal(restoredPlayer.videoDecoderRunMode, 1);
  for (let preset = 0; preset < 4; preset++) {
    const p = new PlayerSettingsModel();
    const r = new CameraDataModel();
    UserConfiguration.restore(UserConfiguration.preset(preset), p, r);
    assert.equal(p.enableVideoDump, false);
    assert.equal(p.resumeLastPosition, false, 'Presets leave resume disabled');
    assert.equal(r.enableVideoDump, false);
    assert.equal(p.videoDecoderRunMode, preset === 1 ? 1 : 0);
    assert.equal(r.cameraHeight, preset === 2 ? 720 : 1080);
    assert.equal(r.frameRate, preset === 3 ? 60 : 30);
  }
  const pd = new PlayerSettingsDraft();
  assert.equal(pd.resumeLastPosition, false);
  pd.load(player);
  assert.equal(pd.resumeLastPosition, true);
  pd.resumeLastPosition = false;
  assert.equal(player.resumeLastPosition, true, 'Unapplied draft must not change resume');
  pd.runMode = 0;
  assert.equal(player.videoDecoderRunMode, 1);
  assert.equal(pd.apply(player), true);
  assert.equal(player.enableVideoDump, false);
  assert.equal(player.resumeLastPosition, false);
  const rd = new RecorderSettingsDraft();
  rd.load(camera, true);
  rd.frameRate = 1;
  rd.cropPercent = 50;
  rd.preprocMode = 2;
  rd.dropFrameRate = 1;
  assert.equal(camera.cropPercent, 90);
  assert.equal(rd.toCamera('').frameRate, 60);
  assert.equal(rd.apply(camera), true);
  assert.equal(camera.cropPercent, 50);
  assert.equal(camera.dropToFrameRate, 30);
  assert.match(ConfigurationFeedback.recordingConstraint(camera, 25), /API 26/);
  camera.isSync = 1;
  assert.match(ConfigurationFeedback.recordingConstraint(camera, 26), /异步/);
  const bufferDraft = new RecorderSettingsDraft();
  bufferDraft.inputMode = 1;
  bufferDraft.videoDump = true;
  const bufferCamera = new CameraDataModel();
  assert.equal(bufferDraft.apply(bufferCamera), true);
  assert.equal(bufferCamera.bufferInput, true);
  assert.equal(bufferCamera.enableVideoDump, true);
  assert.equal(ConfigurationFeedback.recordingConstraint(bufferCamera, BUFFER_RECORDING_MIN_API), '');
  assert.match(ConfigurationFeedback.recordingConstraint(bufferCamera, BUFFER_RECORDING_MIN_API - 1), /API 23/);
  for (const field of ['codec', 'resolution', 'frameRate', 'preprocMode', 'dualOutput']) {
    const incompatible = new RecorderSettingsDraft();
    incompatible.inputMode = 1;
    incompatible[field] = field === 'codec' || field === 'resolution' ? 0 : 1;
    assert.equal(incompatible.apply(new CameraDataModel()), false, field);
  }
  const bufferSnapshot = UserConfiguration.capture(player, bufferCamera);
  const restoredBuffer = new CameraDataModel();
  UserConfiguration.restore(bufferSnapshot, new PlayerSettingsModel(), restoredBuffer);
  assert.equal(restoredBuffer.bufferInput, true);
  assert.equal(restoredBuffer.cameraHeight, FULL_HD_HEIGHT);
  bufferCamera.recordAudio = false;
  bufferCamera.bufferGrayscale = true;
  bufferCamera.bufferWatermark = true;
  const effectsSnapshot = UserConfiguration.capture(player, bufferCamera);
  const restoredEffects = new CameraDataModel();
  UserConfiguration.restore(effectsSnapshot, new PlayerSettingsModel(), restoredEffects);
  assert.equal(restoredEffects.recordAudio, false);
  assert.equal(restoredEffects.bufferGrayscale, true);
  assert.equal(restoredEffects.bufferWatermark, true);
  for (const length of [25, 26]) {
    const legacy = new CameraDataModel();
    legacy.recordAudio = false;
    UserConfiguration.restore({ ...effectsSnapshot, recorder: effectsSnapshot.recorder.slice(0, length) },
      new PlayerSettingsModel(), legacy);
    assert.equal(legacy.recordAudio, true, 'Old settings retain the original audio recording behavior');
    assert.equal(legacy.bufferGrayscale, false);
    assert.equal(legacy.bufferWatermark, false);
  }
  const legacySurface = new CameraDataModel();
  UserConfiguration.restore({ ...bufferSnapshot,
    recorder: bufferSnapshot.recorder.slice(0, LEGACY_RECORDER_FIELD_COUNT) },
    new PlayerSettingsModel(), legacySurface);
  assert.equal(legacySurface.bufferInput, false);
  bufferSnapshot.recorder[1] = 1;
  const invalidBuffer = new CameraDataModel();
  UserConfiguration.restore(bufferSnapshot, new PlayerSettingsModel(), invalidBuffer);
  assert.equal(invalidBuffer.bufferInput, false, 'Reject persisted HDR/Buffer combination');
  failPreferenceOpen = true;
  await assert.rejects(() => ConfigurationStore.open({}));
  failPreferenceOpen = false;
  await ConfigurationStore.open({});
  const pending = ConfigurationStore.save(snapshot);
  snapshot.player[0] = 99;
  await pending;
  assert.notEqual((await ConfigurationStore.load()).player[0], 99);
  const savedPlayer = new PlayerSettingsModel();
  UserConfiguration.restore(await ConfigurationStore.load(), savedPlayer, new CameraDataModel());
  assert.equal(savedPlayer.resumeLastPosition, true, 'Enabled resume survives persistence');
  savedPlayer.resumeLastPosition = false;
  await ConfigurationStore.save(UserConfiguration.capture(savedPlayer, camera));
  savedPlayer.resumeLastPosition = true;
  UserConfiguration.restore(await ConfigurationStore.load(), savedPlayer, new CameraDataModel());
  assert.equal(savedPlayer.resumeLastPosition, false, 'Disabled resume survives persistence');
  await ConfigurationStore.save(UserConfiguration.preset(2), true);
  assert.equal((await ConfigurationStore.load(true)).recorder[4], 720);
  failPreferenceWrite = true;
  await assert.rejects(() => ConfigurationStore.save(UserConfiguration.preset(1)));
  failPreferenceWrite = false;
  await ConfigurationStore.save(UserConfiguration.preset(3));
  assert.equal((await ConfigurationStore.load()).recorder[5], 60);
  const committed = preferenceValues.get('current.snapshot');
  preferenceValues.set('current.snapshot', [1, 999, 0, 0]);
  assert.equal((await ConfigurationStore.load()).player.length, 0);
  preferenceValues.set('current.snapshot', committed);
  assert.equal(preferenceValues.size, 2, 'One stored value is expected per complete configuration');
  console.info('Configuration: round trip, presets, invalid values, draft isolation, write ordering, and retry passed');
}

async function testResumeLastPosition() {
  const history = new PlaybackHistoryModel();
  await history.load({});
  await history.update('file://resume', 'resume', 12_000_000, 60_000_000);
  assert.equal(history.getResumePosition('file://resume', 60_000_000), 0, 'Resume is off by default');
  assert.equal(history.getResumePosition('file://resume', 60_000_000, false), 0);
  assert.equal(history.getResumePosition('file://resume', 60_000_000, true), 12_000_000);
  assert.equal(history.getResumePosition('file://resume', 14_000_000, true), 0, 'Near-end history restarts');
  assert.equal(history.getResumePosition('file://missing', 60_000_000, true), 0);
  assert.equal(history.getResumePosition('file://resume', 0, true), 0);
  const reloaded = new PlaybackHistoryModel();
  await reloaded.load({});
  assert.equal(reloaded.getResumePosition('file://resume', 60_000_000), 0);
  assert.equal(reloaded.getResumePosition('file://resume', 60_000_000, true), 12_000_000,
    'Turning resume off preserves history for later opt-in');
  console.info('Playback resume: default off, opt-in, retained history, persistence and near-end restart passed');
}

async function testDumpCleanup() {
  resetIo();
  names = ['recording_123_primary.h265', 'recording_123_primary.h265.session.txt',
    'recording_123_secondary.h265', 'recording_123.mp4', 'VideoDecoderOut_nv12_123.yuv',
    'recording_123_primary.h265.session.txt.pending', '../recording_123_primary.h265'];
  stats = new Map(names.map((name) => ['/files/' + name, 16]));
  recordingActive = true;
  await assert.rejects(() => DumpFilesModel.removeSession('/files', 'recording_123'));
  assert.equal(calls.length, 0);
  recordingActive = false;
  assert.equal(MediaFileActivity.beginLaunch(), true);
  await assert.rejects(() => DumpFilesModel.removeSession('/files', 'recording_123'));
  MediaFileActivity.endLaunch();
  onUnlink = () => { assert.equal(MediaFileActivity.beginLaunch(), false); };
  assert.equal(await DumpFilesModel.removeSession('/files', 'recording_123'), 3);
  onUnlink = () => { throw new Error('unlink failed'); };
  await assert.rejects(() => DumpFilesModel.removeSession('/files', 'recording_123'));
  onUnlink = () => {};
  assert.equal(MediaFileActivity.beginLaunch(), true, 'Failed cleanup must release the startup guard');
  MediaFileActivity.endLaunch();
  assert.equal(calls.filter((call) => call.startsWith('unlink:')).length, 3);
  assert.ok(!calls.some((call) => call.includes('.mp4') || call.includes('.pending') || call.includes('/../')));
  assert.equal(await DumpFilesModel.removeSession('/files', '../recording_123'), 0);
  console.info('Dump cleanup: idle checks, session grouping, sidecars, and unrelated-file protection passed');
}

function testPreprocessing() {
  let cases = 0;
  for (const [width, height] of [[1920, 1080], [3840, 2160], [1280, 720], [1080, 1920], [1919, 1079]]) {
    for (const mode of [0, 1, 2]) {
      for (const percent of [50, 75, 90, 100]) {
        for (const target of [360, 480, 720, 1080, 4320]) {
          const plan = RecorderPreprocessModel.plan(width, height, 60, mode, percent, target, target, 30);
          assert.equal(plan.cropLeft % 2, 0);
          assert.equal(plan.cropTop % 2, 0);
          assert.equal(plan.cropWidth % 2, 0);
          assert.equal(plan.cropHeight % 2, 0);
          assert.ok(plan.cropLeft + plan.cropWidth <= width);
          assert.ok(plan.cropTop + plan.cropHeight <= height);
          assert.ok(plan.primaryWidth <= width && plan.primaryHeight <= height);
          assert.ok(plan.secondaryWidth <= width && plan.secondaryHeight <= height);
          if (mode !== 0) { assert.equal(plan.primaryWidth % 2 + plan.primaryHeight % 2, 0); }
          assert.equal(plan.outputFrameRate, 30);
          cases++;
        }
      }
    }
  }
  const plan = RecorderPreprocessModel.plan(1920, 1080, 30, 2, 75, 720, 720, 60);
  assert.equal([plan.cropLeft, plan.cropTop, plan.cropWidth, plan.cropHeight].join(','), '240,134,1440,810');
  assert.equal(plan.outputFrameRate, 30);
  const data = new CameraDataModel();
  data.preprocMode = 2;
  RecorderPreprocessModel.apply(data);
  assert.equal(data.cropRight - data.cropLeft + 1, 1440);
  assert.equal(data.cropBottom - data.cropTop + 1, 810);
  assert.equal(data.downsamplingWidth, 1280);
  assert.equal(data.downsamplingHeight, 720);
  console.info(`Preprocessing: ${cases} combinations and inclusive crop bounds passed`);
}

function resetIo() {
  playbackState = 0; recordingActive = false; destinations = ['file://saved'];
  calls = []; copyFails = false; compressFails = false; onPicker = () => {};
  freeBytes = 1024 * 1024 * 1024;
}

async function testDumpGroups() {
  names = ['recording_123_primary.h265', 'recording_123_secondary.h265',
    'recording_123_primary.h265.session.txt', 'recording_124_primary.h264',
    'VideoDecoderOut_nv12_123.yuv', 'VideoDecoderOut_nv12_123.yuv.layout.txt',
    'VideoDecoderOut_nv12_123.yuv.session.txt', 'recording_125_gone.h265',
    'recording_123_primary.h265.session.txt.pending', 'other.mp4'];
  stats = new Map(names.filter((name) => !name.includes('gone')).map((name) => ['/files/' + name, 16]));
  texts.set('/files/recording_123_primary.h265.session.txt', 'state=size_limit\nbytes=16');
  texts.set('/files/VideoDecoderOut_nv12_123.yuv.session.txt', 'state=completed\nbytes=16');
  const groups = await DumpFilesModel.sessions('/files');
  assert.equal(groups.length, 3);
  assert.equal(groups.find((group) => group.id === 'recording_123').files.length, 3);
  assert.equal(groups.find((group) => group.id === 'VideoDecoderOut_nv12_123.yuv').files.length, 3);
  assert.equal(groups.find((group) => group.id === 'recording_123').status, '达到容量限制');
  assert.ok(groups.every((group) => group.files.every((file) => !file.name.endsWith('.pending'))));
  console.info('Dump grouping: primary/secondary, sidecars, replaced files, and unrelated files passed');
}

async function testDumpExports() {
  const context = { filesDir: '/files', cacheDir: '/cache' };
  const entry = { name: 'recording_123_primary.h265', path: '/files/recording_123_primary.h265', bytes: 16 };
  const session = { id: 'recording_123', files: [entry], bytes: 16 };
  resetIo();
  destinations = [];
  assert.equal(await DumpFilesModel.exportSession(context, session), false);
  assert.equal(calls.length, 0);
  resetIo();
  onPicker = () => { recordingActive = true; };
  await assert.rejects(() => DumpFilesModel.exportSession(context, session));
  assert.equal(calls.length, 0);
  resetIo();
  onPicker = () => { playbackState = 1; };
  await assert.rejects(() => DumpFilesModel.exportFile(context, entry));
  assert.equal(calls.length, 0);
  resetIo();
  freeBytes = 128 * 1024 * 1024;
  await assert.rejects(() => DumpFilesModel.exportSession(context, session));
  assert.equal(calls.length, 0);
  resetIo();
  assert.equal(await DumpFilesModel.exportSession(context, session), true);
  assert.ok(calls.includes('zip:1:0'));
  assert.ok(calls.includes('copy'));
  assert.equal(calls.filter((call) => call.startsWith('close:')).length, 2);
  assert.equal(calls.filter((call) => call.startsWith('unlink:/cache/')).length, 1);
  resetIo();
  compressFails = true;
  await assert.rejects(() => DumpFilesModel.exportSession(context, session));
  assert.equal(calls.filter((call) => call.startsWith('unlink:/cache/')).length, 1);
  assert.ok(!calls.some((call) => call.startsWith('open:')));
  resetIo();
  copyFails = true;
  await assert.rejects(() => DumpFilesModel.exportFile(context, entry));
  assert.equal(calls.filter((call) => call.startsWith('close:')).length, 2);
  console.info('Dump export: cancellation, activity recheck, space, ZIP cleanup, and fd cleanup passed');
}

async function testDumpCloseFailure(mode) {
  const { MediaFileActivity } = load(path.join(sourceRoot, 'model/MediaFileActivity.ets'));
  const context = { filesDir: '/files', cacheDir: '/cache' };
  const entry = { name: 'sample.yuv', path: '/files/sample.yuv', bytes: 16 };
  const io = mocks['@kit.CoreFileKit'].fileIo;
  const copyError = new Error('Copy failed before cleanup');
  const closeError = Object.assign(new Error('Close outcome unknown'), { code: 13900005 });
  resetIo();
  io.copyFile = async () => {
    if (mode === 'dump-copy-close') { throw copyError; }
  };
  io.close = async file => {
    calls.push('close:' + file.fd);
    throw closeError;
  };
  await assert.rejects(DumpFilesModel.exportFile(context, entry), error => mode === 'dump-copy-close' ?
    error === copyError : error.message.includes('无法确认导出文件已关闭'));
  assert.deepEqual(calls.filter(call => call.startsWith('close:')), ['close:' + destinations[0], 'close:' + entry.path]);
  assert.equal(MediaFileActivity.isCleanupUnconfirmed(), true);
  assert.equal(MediaFileActivity.beginTranscode(), false);
  await assert.rejects(DumpFilesModel.exportFile(context, entry), /无法确认导出文件已关闭/);
  assert.equal(calls.filter(call => call.startsWith('open:')).length, 2);
}

function testDumpCloseFailures() {
  for (const mode of ['dump-copy-close', 'dump-close-only']) {
    const result = spawnSync(process.execPath, [__filename, process.argv[2], mode], { encoding: 'utf8', timeout: 30000 });
    assert.equal(result.status, 0, result.stderr || String(result.error));
  }
}

async function testMediaFileWriter() {
  const { MediaFileWriter } = load(path.join(sourceRoot, 'model/MediaFileWriter.ets'));
  const io = mocks['@kit.CoreFileKit'].fileIo;
  const originalWrite = io.write;
  let output = Buffer.alloc(0);
  io.write = async (_fd, data) => {
    const chunk = Buffer.from(data).subarray(0, 3);
    output = Buffer.concat([output, chunk]);
    return chunk.length;
  };
  try {
    await MediaFileWriter.writeAll(1, 'media-state');
    assert.equal(output.toString(), 'media-state');
    io.write = async () => 0;
    await assert.rejects(() => MediaFileWriter.writeAll(1, 'media-state'), /no progress/);
  } finally { io.write = originalWrite; }
  console.info('Media file writer: partial writes and zero-progress errors passed');
}

async function testRecordingHistory() {
  const { RecordingHistoryModel } = load(path.join(sourceRoot, 'model/RecordingHistoryModel.ets'));
  const legacy = { uri: 'file://old', title: 'old.mp4', secondaryUri: '', recordedAt: 100,
    durationSeconds: 2, summary: 'legacy diagnostic summary', diagnostics: { frames: 60 } };
  preferenceValues.set('entries', JSON.stringify([legacy, null, { sessionId: 123 }]));
  const history = new RecordingHistoryModel();
  await history.load({});
  assert.deepEqual(JSON.parse(JSON.stringify(history.getEntries())), [{ uri: 'file://old', title: 'old.mp4',
    secondaryUri: '', recordedAt: 100, durationSeconds: 2, sessionId: '' }]);
  await history.add('file://new', 'new.mp4', 'file://secondary', 200, 3, 'recording_new', false);
  const entries = JSON.parse(preferenceValues.get('entries'));
  assert.equal(entries.length, 2);
  assert.equal(entries[0].complete, false);
  assert.equal(entries[0].secondaryUri, 'file://secondary');
  assert.equal(entries[1].uri, 'file://old');
  assert.equal(entries.some(entry => 'summary' in entry || 'diagnostics' in entry), false);
  console.info('Recording history: legacy diagnostics stripped, file associations and result state retained');
}

async function testLargeRecordingHistory() {
  const { RecordingHistoryModel } = load(path.join(sourceRoot, 'model/RecordingHistoryModel.ets'));
  const segmentCount = 1001;
  const segmentDuration = 60;
  const segments = Array.from({ length: segmentCount }, (_, index) => ({
    sessionId: 'recording_' + index,
    uri: 'file://primary-' + index,
    secondaryUri: 'file://secondary-' + index,
    title: 'segment-' + index,
    recordedAt: index + 1,
    durationSeconds: segmentDuration,
    complete: true,
  }));
  const durationSeconds = segmentDuration * segmentCount;
  const sessionId = 'long_recording';
  preferenceValues.set('entries', JSON.stringify([{ ...segments[0], sessionId, durationSeconds, segments }]));
  const history = new RecordingHistoryModel();
  await history.load({ filesDir: '/long-recording-history' });
  const group = history.getEntries().find(entry => entry.sessionId === sessionId);
  assert.equal(group.segments.length, segmentCount);
  assert.equal(group.segments.at(-1).secondaryUri, segments.at(-1).secondaryUri);
  assert.equal(group.durationSeconds, group.segments.reduce((total, item) => total + item.durationSeconds, 0));

  await history.add('file://later', 'later.mp4', '', segmentCount + 1, 1);
  const persisted = JSON.parse(preferenceValues.get('entries')).find(entry => entry.sessionId === sessionId);
  assert.equal(persisted.durationSeconds, durationSeconds);
  assert.deepEqual(persisted.segments, segments);
  console.info('Recording history: reload and save preserve all 1,001 legacy segments');
}

function testStorageProtection() {
  const { RecorderDiagnosticsController } = load(path.join(sourceRoot, 'controller/RecorderDiagnosticsController.ets'));
  const controller = new RecorderDiagnosticsController();
  const m = 1048576;
  const diagnostics = { primary: { fileBytes: 0, freeBytes: 1024 * m, dumpBytes: 0 },
    secondary: { fileBytes: 0, freeBytes: 1024 * m, dumpBytes: 0 } };
  assert.equal(controller.estimate(diagnostics, true, false, 1000).remainingSeconds, -1);
  let estimate;
  for (let i = 1; i <= 3; i++) {
    diagnostics.primary.fileBytes = i * m;
    diagnostics.secondary.fileBytes = i * m;
    diagnostics.primary.dumpBytes = i * m;
    estimate = controller.estimate(diagnostics, true, true, (i + 1) * 1000);
  }
  assert.equal(estimate.availableBytes, 1024 * m);
  assert.equal(estimate.bytesPerSecond, 3 * m);
  assert.equal(estimate.remainingSeconds, 256);
  diagnostics.primary.freeBytes = 100 * m;
  assert.equal(controller.estimate(diagnostics, true, false, 5000).shouldStop, false);
  assert.equal(controller.estimate(diagnostics, true, true, 6000).shouldStop, true);
  diagnostics.primary.freeBytes = -1;
  assert.equal(controller.estimate(diagnostics, true, true, 7000).shouldStop, false);
  assert.equal(controller.estimate(diagnostics, true, true, 8000).remainingSeconds, -1);
  const highRate = new RecorderDiagnosticsController();
  diagnostics.primary.freeBytes = 1024 * m;
  diagnostics.primary.fileBytes = 0;
  diagnostics.primary.dumpBytes = 0;
  highRate.estimate(diagnostics, false, true, 1000);
  for (let i = 1; i <= 3; i++) {
    diagnostics.primary.fileBytes = i * 40 * m;
    estimate = highRate.estimate(diagnostics, false, true, (i + 1) * 1000);
  }
  assert.equal(estimate.remainingSeconds, (1024 - 400) / 40, 'Estimate must use the ten-second reserve at high bitrate');
  console.info('Storage protection: warm-up, shared volume, both files/Dump growth, ' +
    'default-off and unknown-space handling passed');
}

function testStorageProtectionClock() {
  const { RecorderDiagnosticsController } = load(path.join(sourceRoot, 'controller/RecorderDiagnosticsController.ets'));
  const controller = new RecorderDiagnosticsController();
  const api = mocks['librecorder.so'].default;
  const uptime = mocks['@kit.BasicServicesKit'].systemDateTime;
  const originalDiagnostics = api.getDiagnostics;
  const originalUptime = uptime.getUptime;
  const originalNow = Date.now;
  const mib = 1048576;
  const diagnostics = { active: true, failure: { stage: '' },
    primary: { fileBytes: 0, freeBytes: 300 * mib, dumpBytes: 0 } };
  const liveDiagnostics = load(path.join(sourceRoot, 'model/RecorderLiveDiagnosticsModel.ets'))
    .RecorderLiveDiagnosticsModel;
  const originalCompact = liveDiagnostics.compact;
  const originalReport = liveDiagnostics.report;
  let wallTime = 1_000_000;
  let monotonicTime = 1000;
  let stops = 0;
  let updates = 0;
  try {
    api.getDiagnostics = () => diagnostics;
    uptime.getUptime = () => monotonicTime;
    Date.now = () => wallTime;
    liveDiagnostics.compact = () => '';
    liveDiagnostics.report = () => '';
    controller.start(false, true, () => { updates++; }, () => { stops++; });
    for (const wallOffset of [0, 1000, 2000, 3000, 3010]) {
      wallTime = 1_000_000 + wallOffset;
      diagnosticTick();
      monotonicTime += 1000;
      diagnostics.primary.fileBytes += 16 * mib;
    }
    assert.equal(updates, 5, 'All diagnostics ticks report progress when the wall clock moves backward');
    assert.equal(stops, 0, 'Wall clock adjustment does not trigger storage protection');
    diagnostics.primary.freeBytes = 100 * mib;
    diagnosticTick();
    assert.equal(stops, 1, 'Actual low space still stops recording');
    assert.equal(diagnosticTick, undefined);
  } finally {
    controller.stop();
    api.getDiagnostics = originalDiagnostics;
    uptime.getUptime = originalUptime;
    Date.now = originalNow;
    liveDiagnostics.compact = originalCompact;
    liveDiagnostics.report = originalReport;
  }
}


async function testRecordingLifecycle() {
  const { RecordingSessionController, RecordingPhase } = load(path.join(sourceRoot, 'controller/RecordingSessionController.ets'));
  const api = mocks['librecorder.so'].default;
  const io = mocks['@kit.CoreFileKit'].fileIo;
  const originalApi = { ...api };
  const originalClose = io.close;
  let stages = [];
  let releaseConfirmed = true;
  let failBegin = false;
  const events = [];
  const stream = { fileBytes: 10, width: 1920, height: 1080, frames: 5, framesPerSecond: 30, bitrate: 1000000 };
  api.getDiagnostics = () => ({ sessionId: 'recording_5000_1', endReason: 'user_stop',
    failure: { stage: '', code: 0, message: '' }, primary: stream, secondary: { ...stream, fileBytes: 0 }, timeline: stages });
  api.markStage = (_id, stage) => { events.push(stage); stages.push({ stage, result: 'ok', elapsedMs: 1 }); };
  api.startNative = () => true;
  api.stopBeginNative = async () => { events.push('stop.begin'); if (failBegin) { throw new Error('queue rejected'); } };
  api.stopEndNative = async () => {
    events.push('stop.end');
    if (releaseConfirmed) { stages.push({ stage: 'native.released', result: 'ok', elapsedMs: 2 }); }
    return { code: releaseConfirmed ? 0 : -1 };
  };
  io.close = async (fd) => { events.push('close:' + fd); };
  function data() {
    return { outputfd: 11, secondaryOutputfd: 12, outputTitle: 'video.mp4', outputUri: 'file://primary',
      secondaryOutputUri: 'file://secondary', primaryDumpPath: '', secondaryDumpPath: '' };
  }
  try {
    let unblock;
    const stopping = new Promise(resolve => { unblock = resolve; });
    const cameraStop = async () => { events.push('camera.stop'); await stopping; };
    const cameraRelease = async () => { events.push('camera.release'); return { feedStopped: true, failures: [] }; };
    const session = new RecordingSessionController();
    session.ready();
    assert.equal(session.start(), true);
    assert.equal(session.start(), false);
    const model = data();
    const first = session.finish({ filesDir: '/files' }, model, cameraStop, cameraRelease);
    const second = session.finish({ filesDir: '/files' }, model, cameraStop, cameraRelease);
    assert.equal(first, second, 'Repeated stop must share one task');
    assert.equal(session.phase, RecordingPhase.FINALIZING);
    assert.equal(session.start(), false);
    assert.equal(events.includes('stop.begin'), false, 'Native EOS cannot start while camera stop is pending');
    unblock();
    const result = await first;
    assert.equal(result.primaryUri, 'file://primary');
    assert.equal(result.secondaryUri, '', 'An empty file is retained but is not offered for playback');
    assert.equal(result.validation[0].uri, 'file://primary');
    assert.equal(result.validation[0].status, 'unavailable');
    assert.ok(result.validation[0].error.length > 0);
    assert.equal(result.complete, true);
    assert.equal(model.outputfd, -1);
    assert.equal(events.filter(x => x === 'stop.end').length, 1);
    assert.ok(events.indexOf('close:11') > events.indexOf('stop.end'));
    assert.equal(events.some(x => x === 'report.save'), false);
    assert.equal(session.phase, RecordingPhase.FINISHED);
    stages = []; events.length = 0; failBegin = true;
    const interrupted = new RecordingSessionController();
    const partialResult = await interrupted.finish({ filesDir: '/files' }, data(), async () => {}, cameraRelease);
    assert.equal(partialResult.complete, true);
    assert.ok(events.includes('stop.end') && events.includes('close:11') && events.includes('camera.release'));
    stages = []; events.length = 0; failBegin = false;
    const coordinator = load(path.join(sourceRoot, 'model/MediaTaskCoordinator.ets')).MediaTaskCoordinator;
    const lease = coordinator.acquire('recording');
    assert.ok(lease);
    try {
      const cleanupFailed = new RecordingSessionController();
      const saved = await cleanupFailed.finish({ filesDir: '/files' }, data(), async () => {}, async () => ({
        feedStopped: true, failures: [{ stage: 'session.release', code: 7400201, releaseUnconfirmed: true }]
      }));
      assert.equal(saved.complete, true);
      assert.equal(saved.cameraCleanupPending, true);
      assert.equal(saved.primaryUri, 'file://primary');
      assert.ok(events.includes('camera.cleanup.session.release'));
      assert.ok(events.includes('camera.release_unconfirmed'));
      assert.equal(events.includes('camera.released'), false);
      assert.equal(coordinator.owns(lease), true);
    } finally { coordinator.release(lease); }
    stages = []; events.length = 0; releaseConfirmed = false; failBegin = false;
    const incomplete = new RecordingSessionController();
    const held = data();
    await assert.rejects(() => incomplete.finish({ filesDir: '/files' }, held, async () => {}, cameraRelease),
      /release was not confirmed/);
    assert.equal(events.some(x => x.startsWith('close:')), false, 'Unconfirmed Native ownership must retain descriptors');
    assert.equal(held.outputfd, 11);
    assert.equal(events.includes('camera.release'), true);
  } finally {
    Object.assign(api, originalApi);
    io.close = originalClose;
  }
  console.info('Recording lifecycle: idempotent stop, camera-before-EOS, rejected begin and descriptor ownership passed');
}

async function testCameraLifecycle() {
  const { CameraSessionController } = load(path.join(sourceRoot, 'controller/CameraSessionController.ets'));
  const events = [];
  const createOutput = (listenFails, stopFails) => ({
    start: async () => { events.push('output.start'); },
    on: () => { if (listenFails) { throw new Error('listener unavailable'); } },
    off: () => { throw new Error('listener unavailable'); },
    stop: async () => { events.push('output.stop'); if (stopFails) { throw new Error('stop failed'); } },
    release: async () => { events.push('output.release'); }
  });
  const session = { stop: async () => { events.push('session.stop'); },
    release: async () => { events.push('session.release'); } };
  const controller = new CameraSessionController();
  let unblock;
  controller.preparing = new Promise(resolve => { unblock = resolve; });
  controller.output = createOutput(true, false);
  controller.session = session;
  await controller.start();
  events.length = 0;
  const stopping = controller.stop(() => { events.push('frame.end'); });
  await Promise.resolve();
  assert.equal(events.length, 0, 'Stop waits for camera preparation');
  unblock();
  assert.equal(await stopping, false);
  assert.equal(events.includes('output.stop'), true, 'Listener failure must not skip output stop');
  assert.equal(events.includes('frame.end'), false, 'No synthetic camera tail frame');
  const release = controller.release();
  assert.equal(release, controller.release());
  await release;
  assert.equal(events.filter(x => x === 'output.release').length, 1, 'Failed off must not skip output release');
  const starting = new CameraSessionController();
  events.length = 0;
  let started;
  starting.output = createOutput(false, false);
  starting.output.start = () => new Promise(resolve => { started = resolve; });
  starting.session = session;
  const startTask = starting.start();
  const releaseTask = starting.release();
  await Promise.resolve();
  assert.equal(events.length, 0);
  started();
  await Promise.all([startTask, releaseTask]);
  assert.ok(events.indexOf('session.stop') < events.indexOf('output.release'));
  const failure = new CameraSessionController();
  events.length = 0;
  failure.output = createOutput(false, true);
  failure.session = session;
  await failure.start();
  await assert.rejects(() => failure.stop(() => {}), { message: 'stop failed' });
  assert.equal(events.includes('session.stop'), true);
  await testCameraBufferLifecycle(CameraSessionController, createOutput, session, events);
  console.info('Camera lifecycle: preparation/start exit races, listener/stop failures, and idempotent release passed');
}

async function testCameraBufferLifecycle(CameraSessionController, createOutput, session, events) {
  const buffer = new CameraSessionController();
  events.length = 0;
  buffer.bufferMode = true;
  buffer.bufferOutput = createOutput(false, false);
  buffer.preview = { release: async () => { events.push('preview.release'); } };
  buffer.session = session;
  await buffer.start();
  assert.equal(events.includes('output.start'), false, 'Session already started the YUV preview stream');
  assert.equal(await buffer.stop(() => { events.push('frame.end'); }), false);
  assert.deepEqual(events, ['session.stop'], 'Stop both preview producers before Native sends EOS');
  await buffer.release();
  assert.equal(events.filter(x => x === 'output.release').length, 1);
  assert.equal(events.filter(x => x === 'preview.release').length, 1);
  assert.equal(events.includes('frame.end'), false, 'Buffer mode does not await a VideoOutput frameEnd');
}

async function testRecordingSegments() {
  const { RecorderSegmentController } = load(path.join(sourceRoot, 'controller/RecorderSegmentController.ets'));
  const { RecordingHistoryModel } = load(path.join(sourceRoot, 'model/RecordingHistoryModel.ets'));
  const policy = new RecorderSegmentController();
  const data = { outputFormat: 2, segmentSeconds: 60, segmentMiB: 256, enableDualOutput: true };
  const snapshot = { active: true, failure: { stage: '' }, endReason: '',
    primary: { fileBytes: 1 }, secondary: { fileBytes: 1 } };
  policy.started(1000);
  assert.equal(policy.due(data, snapshot, 60999), false);
  assert.equal(policy.due(data, snapshot, 61000), true);
  assert.equal(policy.due(data, { ...snapshot, active: false }, 61000), false);
  assert.equal(policy.due({ ...data, outputFormat: 14 }, snapshot, 61000), false);
  assert.equal(policy.due(data, { ...snapshot, secondary: { fileBytes: 256 * 1048576 } }, 1001), true);
  assert.equal(policy.due(data, { ...snapshot, failure: { stage: 'codec' } }, 61000), false);
  const result = index => ({ sessionId: 'segment_' + index, recordedAt: 1000 + index,
    durationSeconds: 60, title: 'part' + index, primaryUri: 'file://' + index, secondaryUri: '', complete: true });
  policy.add(result(1)); policy.add(result(1)); policy.add(result(2));
  assert.equal(policy.result('group').segments.length, 2, 'Repeated completion cannot duplicate segments');
  assert.equal(policy.result('group').durationSeconds, 120);
  assert.equal(policy.result('group', true).complete, false, 'Restart failure leaves completed files accessible');
  const history = new RecordingHistoryModel();
  await history.load({ filesDir: '/private' });
  for (let index = 1; index <= 2; index++) {
    const entry = result(index);
    await history.add(entry.primaryUri, entry.title, '', entry.recordedAt, 60, entry.sessionId, true, 'group');
  }
  const restored = new RecordingHistoryModel();
  await restored.load({ filesDir: '/private' });
  const group = restored.getEntries().find(entry => entry.sessionId === 'group');
  assert.equal(group.segments.length, 2);
  assert.equal(group.durationSeconds, 120);
  assert.equal(group.segments[0].uri, 'file://1', 'Each completed segment survives history restoration');
  await restored.markIncomplete('group');
  const failedGroup = new RecordingHistoryModel();
  await failedGroup.load({ filesDir: '/private' });
  assert.equal(failedGroup.getEntries().find(entry => entry.sessionId === 'group').complete, false);
  assert.equal(failedGroup.getEntries().find(entry => entry.sessionId === 'group').segments.length, 2);
  for (let index = 3; index <= RecorderSegmentController.MAX_SEGMENTS; index++) { policy.add(result(index)); }
  assert.equal(policy.canContinue(), false, 'Stop before the persistent segment limit can truncate history');
  console.info('Recording segments: duration/size thresholds, dual outputs, failure preservation and grouped history passed');
}

async function testRecordingPause() {
  const { RecordingSessionController, RecordingPhase } = load(path.join(sourceRoot,
    'controller/RecordingSessionController.ets'));
  const api = mocks['librecorder.so'].default;
  const originalApi = { ...api };
  const originalNow = Date.now;
  const uptime = mocks['@kit.BasicServicesKit'].systemDateTime;
  const originalUptime = uptime.getUptime;
  let now = 1000;
  let unblock;
  let calls = 0;
  api.getDiagnostics = () => ({ sessionId: 'recording_pause_1' });
  api.startNative = () => true;
  api.setPaused = async (sessionId, paused) => {
    assert.equal(sessionId, 'recording_pause_1');
    calls++;
    if (unblock !== undefined) { await unblock.promise; }
    return { code: 0 };
  };
  try {
    uptime.getUptime = () => now;
    Date.now = () => -9000000;
    const session = new RecordingSessionController();
    assert.equal(await session.setPaused(true), false, 'Ready state cannot pause');
    session.ready();
    assert.equal(session.start(), true);
    now = 3000;
    assert.equal(await session.setPaused(true), true);
    now = 13000;
    assert.equal(session.elapsedSeconds(), 2, 'Paused monotonic time is excluded');
    assert.equal(session.phase, RecordingPhase.PAUSED);
    assert.equal(await session.setPaused(false), true);
    now = 15000;
    Date.now = () => 9000000000;
    assert.equal(session.elapsedSeconds(), 4, 'Resume continues the existing timeline');
    let resolve;
    unblock = { promise: new Promise(yes => { resolve = yes; }) };
    const first = session.setPaused(true);
    const duplicate = session.setPaused(true);
    assert.equal(first, duplicate, 'Repeated taps share one Native operation');
    session.phase = RecordingPhase.FINALIZING;
    resolve();
    assert.equal(await first, true);
    assert.equal(session.phase, RecordingPhase.FINALIZING, 'Late pause cannot reopen a finishing session');
    assert.equal(calls, 3);
    api.setPaused = async () => ({ code: -1 });
    const rejected = new RecordingSessionController();
    rejected.ready(); rejected.start();
    assert.equal(await rejected.setPaused(true), false);
    assert.equal(rejected.phase, RecordingPhase.RECORDING, 'Native failure preserves the displayed state');
  } finally { Date.now = originalNow; uptime.getUptime = originalUptime;
    Object.assign(api, originalApi); delete api.setPaused; }
  console.info('Recording pause: time exclusion, repeated taps, Native rejection and finish race passed');
}

function testSubtitleTimeline() {
  const { SubtitleTimeline, findSubtitleText } = load(path.join(sourceRoot, 'model/SubtitleModel.ets'));
  const { SubtitleStyleModel } = load(path.join(sourceRoot, 'model/SubtitleStyleModel.ets'));
  const cues = [{ startUs: 0, endUs: 3000000000, text: 'long' }];
  for (let index = 1; index <= 10000; index++) {
    cues.push({ startUs: index * 200000, endUs: index * 200000 + 300000, text: String(index) });
  }
  const timeline = new SubtitleTimeline();
  timeline.setCues(cues);
  for (const point of [0, 200000, 400000, 500000, 999999999, 500000, 1500000000, 3000000000]) {
    assert.equal(timeline.textAt(point), findSubtitleText(cues, point), 'Cursor agrees with complete overlap scan');
  }
  assert.equal(timeline.textAt(-1), '');
  timeline.setCues([]);
  assert.equal(timeline.textAt(500000), '');
  const style = new SubtitleStyleModel();
  for (const value of ['123', '-987', '600000', '-600000']) {
    style.delayInput = value; assert.equal(style.applyDelay(), true); assert.equal(style.delayMs, Number(value));
  }
  for (const value of ['600001', '0.5', 'NaN', '', '--1']) {
    style.delayInput = value; assert.equal(style.applyDelay(), false); assert.equal(style.delayMs, -600000);
  }
  style.reset(); assert.equal(style.delayMs, 0); assert.equal(style.delayInput, '0');
  console.info('Subtitle timeline: overlaps, 10,000 cues, forward/backward seeks and signed offset validation passed');
}

function testWebVttBlocks() {
  const { parseSubtitle } = load(path.join(sourceRoot, 'model/SubtitleModel.ets'));
  const vtt = [
    '\uFEFFWEBVTT - Example\r\n00:00.000 --> 00:10.000\r\nheader metadata',
    'NOTE\ttranslator\r\n00:00.000 --> 00:10.000\r\ninternal note',
    'STYLE\r\n00:00.000 --> 00:10.000\r\nstyle content',
    'REGION\r\n00:00.000 --> 00:10.000\r\nregion content',
    'malformed\r\nextra line\r\n00:00.000 --> 00:10.000\r\nignored',
    'NOTEworthy\r\n00:01.000 --> 00:02.000 align:start\r\n<b>First</b>',
    '00:02.000 --> 00:03.000\r\nSecond'
  ].join('\r\n\r\n');
  const cues = parseSubtitle(vtt, 'caption.VTT?source=local');
  assert.equal(cues.length, 2);
  assert.equal(cues[0].text, 'First');
  assert.equal(cues[0].startUs, 1000000);
  assert.equal(cues[1].text, 'Second');
  assert.equal(parseSubtitle('WEBVTTX\n\n00:01.000 --> 00:02.000\nText', 'caption.vtt').length, 0);
  assert.equal(parseSubtitle('1\r\n00:00:01,000 --> 00:00:02,000\r\nText', 'caption.srt').length, 1);
}

async function testOutputValidation() {
  const { RecordingOutputValidation } = load(path.join(sourceRoot, 'model/RecordingOutputValidation.ets'));
  const expected = { width: 1920, height: 1080, hasAudio: false, durationMs: 10000, fileBytes: 100 };
  assert.equal(RecordingOutputValidation.compare('primary', false, expected, { ...expected }).status, 'matched');
  const changed = RecordingOutputValidation.compare('secondary', true, expected,
    { width: 1280, height: 720, hasAudio: true, durationMs: 7000, fileBytes: 90 });
  assert.equal(changed.status, 'different');
  assert.equal(changed.differences.join(','), 'dimensions,audio,duration,size');
  assert.equal(RecordingOutputValidation.compare('p', false, expected, { ...expected, durationMs: 11499 }).status, 'matched');
  assert.equal(RecordingOutputValidation.compare('p', false, expected, { ...expected, hasAudio: undefined }).status, 'unavailable');
  assert.equal(RecordingOutputValidation.compare('p', false, expected, { ...expected, durationMs: NaN }).status, 'unavailable');
  const events = [];
  mocks['@kit.MediaKit'] = { media: { createAVMetadataExtractor: async () => ({
    set fdSrc(source) { events.push('source:' + source.fd); },
    fetchMetadataWithTimeout: async () => ({ videoWidth: '1920', videoHeight: '1080', duration: '10000', hasAudio: 'no' }),
    release: async () => { events.push('extractor.release'); }
  }) } };
  const { RecordingMetadataReader } = load(path.join(sourceRoot, 'controller/RecordingMetadataReader.ets'));
  const failed = await RecordingMetadataReader.validate('primary', false, expected, false);
  assert.equal(failed.status, 'unavailable');
  assert.match(failed.error, /close failed/);
  const io = mocks['@kit.CoreFileKit'].fileIo;
  const originalClose = io.close;
  io.close = async (file) => { events.push('file.close:' + file.fd); };
  stats.set('file://validation', 100);
  try {
    const checked = await RecordingMetadataReader.validate('file://validation', true, expected, true);
    assert.equal(checked.status, 'matched');
    assert.equal(checked.secondary, true);
    assert.equal(events.join(','), 'source:file://validation,extractor.release,file.close:file://validation');
    mocks['@kit.MediaKit'].media.createAVMetadataExtractor = async () => ({
      fetchMetadataWithTimeout: async () => { throw new Error('extractor error 5400106'); },
      release: async () => { events.push('extractor.release'); }
    });
    const unreadable = await RecordingMetadataReader.validate('file://validation', false, expected, true);
    assert.equal(unreadable.uri, 'file://validation');
    assert.match(unreadable.error, /5400106/);
    assert.equal(unreadable.status, 'unavailable');
    const { RecorderSegmentController } = load(path.join(sourceRoot, 'controller/RecorderSegmentController.ets'));
    const segments = new RecorderSegmentController();
    for (let index = 0; index < 2; index++) {
      segments.add({ sessionId: 'segment_' + index, recordedAt: 1, durationSeconds: 10, title: 'part',
        primaryUri: 'primary', secondaryUri: 'secondary', complete: true, validation: [checked, unreadable] });
    }
    assert.equal(segments.result('group').segments[1].validation.length, 2);
  } finally { io.close = originalClose; delete mocks['@kit.MediaKit']; }
  console.info('Recording output: expected/actual, duration tolerance, missing metadata, cleanup and segment results passed');
}

async function testPlaybackStartup() {
  const { PlaybackStartupController } = load(path.join(sourceRoot, 'controller/PlaybackStartupController.ets'));
  const { MediaTaskCoordinator } = load(path.join(sourceRoot, 'model/MediaTaskCoordinator.ets'));
  const api = mocks['libplayer.so'].default;
  const io = mocks['@kit.CoreFileKit'].fileIo;
  const originalApi = { ...api };
  const originalIo = { ...io };
  let completion;
  let closes = 0;
  let size = 100;
  io.openSync = () => ({ fd: 81 });
  io.statSync = () => ({ size });
  io.closeSync = () => { closes++; };
  api.playAsync = async (_options, cb) => {
    completion = cb; playbackState = 4; return { started: false, completionOwned: true };
  };
  try {
    const result = await PlaybackStartupController.launch(undefined, 'file', new PlayerSettingsModel(), false,
      () => {}, () => {});
    assert.equal(result.kind, 'releasing');
    assert.equal(result.kind, 'releasing');
    assert.equal(closes, 0, 'Failed Native startup keeps the descriptor until the completion callback');
    assert.equal(MediaTaskCoordinator.busy(), true);
    completion({ success: false, reason: 'error' });
    assert.equal(closes, 1);
    assert.equal(MediaTaskCoordinator.busy(), false);
    playbackState = 0;
    size = 0;
    assert.equal((await PlaybackStartupController.launch(undefined, 'empty', new PlayerSettingsModel(), false,
      () => { throw new Error('Empty file must not start'); }, () => {})).reason, 'empty');
    assert.equal(closes, 2);
    assert.equal(MediaTaskCoordinator.busy(), false);
    size = 100;
    api.playAsync = async () => ({ started: false, completionOwned: false });
    assert.equal((await PlaybackStartupController.launch(undefined, 'invalid', new PlayerSettingsModel(), false,
      () => {}, () => {})).kind, 'rejected');
    assert.equal(closes, 3);
    assert.equal(MediaTaskCoordinator.busy(), false);
  } finally { Object.assign(api, originalApi); Object.assign(io, originalIo); playbackState = 0; }
  console.info('Playback startup: empty input, rejected startup, delayed Native completion and fd/lease ownership passed');
}

async function testPlaybackUriAccess() {
  const { PlaybackUriAccessController } = load(path.join(sourceRoot, 'controller/PlaybackUriAccessController.ets'));
  const uri = 'file://docs/storage/Users/currentUser/Movies/video.mp4';
  assert.equal(await PlaybackUriAccessController.persistDocumentUri(uri), true);
  await PlaybackUriAccessController.prepare(uri, {});
  assert.deepEqual(playbackUriAccessEvents.slice(0, 3), ['persist:' + uri, 'check:' + uri, 'activate:' + uri]);
  assert.equal(await PlaybackUriAccessController.persistDocumentUri('file://media/Photo/1/video.mp4'), true);
  await PlaybackUriAccessController.prepare('file://media/Photo/1/video.mp4', {});
  assert.equal(playbackUriAccessEvents.includes('query:uri:file://media/Photo/1/video.mp4'), true);
  assert.equal(playbackUriAccessEvents.includes('getAssets:file://media/Photo/1/video.mp4'), true);
  assert.equal(calls.includes('photo.close'), true, 'Media asset query is always closed');
  assert.equal(calls.at(-1), 'photo.release');
  failPlaybackResultClose = true;
  await PlaybackUriAccessController.prepare('file://media/Photo/1/video.mp4', {});
  assert.equal(calls.at(-1), 'photo.release', 'Release still runs after FetchResult.close fails');
  failPlaybackResultClose = false;
  failPlaybackAssetLookup = true;
  await PlaybackUriAccessController.prepare('file://media/Photo/1/video.mp4', {});
  failPlaybackAssetLookup = false;
  console.info('Playback URI access: persisted documents and PhotoAccessHelper media lookup passed');
}

async function testVideoOnlyPermissions() {
  const checked = [];
  const requested = [];
  mocks['@kit.AbilityKit'] = {
    abilityAccessCtrl: { GrantStatus: { PERMISSION_GRANTED: 0 }, createAtManager: () => ({
      checkAccessToken: async (_token, permission) => { checked.push(permission); return -1; },
      requestPermissionsFromUser: async (_context, permissions) => {
        requested.push(...permissions); return { authResults: permissions.map(() => 0) };
      }
    }) },
    bundleManager: { BundleFlag: { GET_BUNDLE_INFO_WITH_APPLICATION: 1 },
      getBundleInfoForSelf: async () => ({ appInfo: { accessTokenId: 1 } }) }
  };
  try {
    const { requestRecordPermissions } = load(path.join(sourceRoot, 'common/utils/PermissionUtil.ets'));
    assert.equal(await requestRecordPermissions({}, false), true);
    assert.equal(checked.join(','), 'ohos.permission.CAMERA');
    assert.equal(requested.join(','), 'ohos.permission.CAMERA');
    checked.length = 0; requested.length = 0;
    assert.equal(await requestRecordPermissions({}, true), true);
    assert.equal(requested.join(','), 'ohos.permission.CAMERA,ohos.permission.MICROPHONE');
  } finally { delete mocks['@kit.AbilityKit']; }
  console.info('Video-only permissions: microphone is neither checked nor requested; audio mode requests both passed');
}

async function testScreenOn() {
  const { ScreenOnController: screen } = load(path.join(sourceRoot, 'controller/ScreenOnController.ets'));
  const applied = [];
  let hold;
  let entered;
  let fail = false;
  const target = { setWindowKeepScreenOn: async value => {
    if (fail) { fail = false; throw new Error('window unavailable'); }
    if (value && hold) { entered(); await hold; }
    applied.push(value);
  } };
  await screen.unbind();
  await screen.setForeground(true);
  await screen.bind(target);
  assert.deepEqual(applied, [false], 'Idle foreground window follows system timeout');
  await screen.setPlaybackActive(true);
  await screen.setRecordingActive(true);
  await screen.setPlaybackActive(false);
  assert.equal(applied.at(-1), true, 'Recording still owns screen-on after playback ends');
  await screen.setForeground(false);
  assert.equal(applied.at(-1), false);
  await screen.setForeground(true);
  assert.equal(applied.at(-1), true);
  await screen.setRecordingActive(false);
  assert.equal(applied.at(-1), false);
  fail = true;
  await screen.setPlaybackActive(true);
  assert.equal(applied.at(-1), false);
  await screen.setPlaybackActive(true);
  assert.equal(applied.at(-1), true, 'An unchanged state retries a failed window write');
  await screen.setPlaybackActive(false);
  let release;
  hold = new Promise(resolve => { release = resolve; });
  const started = new Promise(resolve => { entered = resolve; });
  const enabling = screen.setPlaybackActive(true);
  await started;
  const disabling = screen.setPlaybackActive(false);
  release();
  await Promise.all([enabling, disabling]);
  assert.equal(applied.at(-1), false, 'An in-flight enable cannot overwrite pause');
  hold = undefined;
  await screen.setPlaybackActive(true);
  const replacement = [];
  await screen.bind({ setWindowKeepScreenOn: async value => { replacement.push(value); } });
  assert.equal(applied.at(-1), false, 'Rebinding disables the old window');
  assert.equal(replacement.at(-1), true);
  await screen.unbind();
  assert.equal(replacement.at(-1), false);
  await screen.bind(target);
  assert.equal(applied.at(-1), false, 'Recreated window does not inherit destroyed task ownership');
  await screen.unbind();
  console.info('Screen-on: idle, playback, recording, background, serial writes, retry and window replacement passed');
}

async function testRecorderFailureDetails() {
  const { RecorderLaunchController } = load(path.join(sourceRoot, 'controller/RecorderLaunchController.ets'));
  const { MediaSessionStore } = load(path.join(sourceRoot, 'model/MediaSessionStore.ets'));
  const helperKit = mocks['@kit.MediaLibraryKit'].photoAccessHelper;
  const api = mocks['librecorder.so'].default;
  const originalHelper = { ...helperKit };
  const originalApi = { ...api };
  const events = [];
  const assets = new Set();
  let count = 0;
  let mode = '';
  let active = false;
  const error = Object.assign(new Error('Encoder Configure rejected'), { code: 5400105 });
  helperKit.PhotoType = { VIDEO: 2 };
  helperKit.MediaAssetChangeRequest = { async deleteAssets(context, uris) {
    events.push('discard');
    if (mode === 'decline') { throw new Error('Declined'); }
    uris.forEach(uri => assets.delete(uri));
  } };
  helperKit.getPhotoAccessHelper = () => ({
    createAsset: async () => {
      if (mode === 'secondary' && assets.size === 1) { throw new Error('Secondary creation failed'); }
      const uri = 'file://recording/' + (++count);
      assets.add(uri);
      return uri;
    },
    release: async () => { events.push('release'); }
  });
  api.initNative = async () => {
    active = true;
    if (mode === 'init') { throw error; }
    return { code: 0, outputId: 'surface' };
  };
  api.stopEndNative = async () => { events.push('stop'); active = false; };
  api.getDiagnostics = () => ({ active });
  const io = mocks['@kit.CoreFileKit'].fileIo;
  const originalClose = io.close;
  const originalOpen = io.open;
  const originalBegin = MediaSessionStore.begin;
  const originalFinish = MediaSessionStore.finish;
  MediaSessionStore.begin = async () => {};
  MediaSessionStore.finish = async () => {};
  io.open = async () => ({ fd: count });
  io.close = async () => { events.push('close'); };
  try {
    for (mode of ['secondary', 'init', 'route', 'decline']) {
      events.length = 0;
      assets.clear();
      const notices = [];
      const ui = { getHostContext: () => ({ filesDir: '/private' }),
        getPromptAction: () => ({ showToast: options => notices.push(options.message) }),
        getRouter: () => ({ async pushUrl() { throw new Error('Route failed'); } }) };
      const data = new CameraDataModel();
      data.enableDualOutput = true;
      assert.equal(await new RecorderLaunchController().launch(ui, data), false);
      assert.deepEqual(events, mode === 'secondary' ? ['release', 'close', 'discard'] :
        ['release', 'stop', 'close', 'close', 'discard']);
      assert.equal(data.outputfd, -1);
      assert.equal(data.secondaryOutputfd, -1);
      assert.equal(assets.size, mode === 'decline' ? 2 : 0);
      if (mode === 'init') { assert.equal(notices[0], String(error)); }
      if (mode === 'decline') { assert.equal(notices[1].id, 'app.string.recorder_gallery_cleanup_failed'); }
    }
  } finally {
    for (const key of Object.keys(helperKit)) { delete helperKit[key]; }
    for (const key of Object.keys(api)) { delete api[key]; }
    Object.assign(helperKit, originalHelper);
    Object.assign(api, originalApi);
    io.close = originalClose;
    io.open = originalOpen;
    MediaSessionStore.begin = originalBegin;
    MediaSessionStore.finish = originalFinish;
  }
  console.info('Recording failure: partial asset creation, Native or route failures, gallery deletion and decline passed');
}

async function testMetadataCleanupFailure(mode) {
  const events = [];
  const uri = 'file://metadata-cleanup';
  const io = mocks['@kit.CoreFileKit'].fileIo;
  stats.set(uri, 100);
  const expected = { width: 1920, height: 1080, hasAudio: false, durationMs: 10000, fileBytes: 100 };
  const failRelease = mode !== 'metadata-close';
  mocks['@kit.MediaKit'] = { media: { createAVMetadataExtractor: async () => ({
    set fdSrc(source) { events.push('borrow:' + source.fd); },
    fetchMetadataWithTimeout: async () => {
      if (mode === 'metadata-read-release') { throw new Error('Original metadata read failure'); }
      return { videoWidth: '1920', videoHeight: '1080', duration: '10000', hasAudio: 'no' };
    },
    release: async () => {
      events.push('release');
      if (failRelease) { throw new Error('Extractor release failed'); }
    }
  }) } };
  io.close = async () => {
    events.push('close');
    throw Object.assign(new Error('File close failed'), { code: 13900005 });
  };
  const { RecordingMetadataReader } = load(path.join(sourceRoot, 'controller/RecordingMetadataReader.ets'));
  const { MediaFileActivity } = load(path.join(sourceRoot, 'model/MediaFileActivity.ets'));
  const result = await RecordingMetadataReader.validate(uri, false, expected, true);
  assert.equal(result.status, 'unavailable');
  assert.match(result.error, /请重启应用/);
  if (mode === 'metadata-read-release') {
    assert.match(result.error, /^Error: Original metadata read failure/);
  } else {
    assert.equal(result.actual.fileBytes, expected.fileBytes);
  }
  assert.equal(MediaFileActivity.isCleanupUnconfirmed(), true);
  assert.equal(MediaFileActivity.beginLaunch(), false);
  await RecordingMetadataReader.read(uri, 'Recording');
  assert.deepEqual(events, failRelease ? ['borrow:' + uri, 'release'] : ['borrow:' + uri, 'release', 'close']);
}

function testMetadataCleanupFailures() {
  for (const mode of ['metadata-close', 'metadata-release', 'metadata-read-release']) {
    const result = spawnSync(process.execPath, [__filename, process.argv[2], mode], { encoding: 'utf8', timeout: 30000 });
    assert.equal(result.status, 0, result.stderr || result.error?.message);
  }
}

async function main() {
  await testScreenOn();
  await testRecorderFailureDetails();
  await testVideoOnlyPermissions();
  await testOutputValidation();
  testMetadataCleanupFailures();
  await testPlaybackStartup();
  await testPlaybackUriAccess();
  testSubtitleTimeline();
  testWebVttBlocks();
  await testRecordingPause();
  testLiveDiagnostics();
  await testConfiguration();
  await testResumeLastPosition();
  testPreprocessing();
  await testDumpGroups();
  await testDumpExports();
  testDumpCloseFailures();
  await testDumpCleanup();
  await testMediaFileWriter();
  await testRecordingHistory();
  await testLargeRecordingHistory();
  testStorageProtection();
  testStorageProtectionClock();
  await testRecordingLifecycle();
  await testCameraLifecycle();
  await testRecordingSegments();
}
const mode = process.argv[3];
(mode?.startsWith('metadata-') ? testMetadataCleanupFailure(mode) : (mode ? testDumpCloseFailure(mode) : main()))
  .catch((error) => { console.error(error); process.exitCode = 1; });
