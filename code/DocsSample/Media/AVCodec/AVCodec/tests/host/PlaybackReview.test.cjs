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

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(path.resolve(process.argv[2]));
const sourceRoot = path.resolve(__dirname, '../../entry/src/main/ets');
function check(actual, expected, message) {
  console.info('Playback review:', message, { actual, expected });
  assert.deepEqual(actual, expected, message);
}
function deferred() {
  let resolve, reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}
function load(relative, mocks = {}, globals = {}) {
  const file = path.join(sourceRoot, relative);
  const compiled = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
  });
  const module = { exports: {} };
  vm.runInNewContext(compiled.outputText, { module, exports: module.exports, ...globals,
    require(name) { if (!(name in mocks)) { throw Error('Unexpected dependency: ' + name); } return mocks[name]; }
  }, { filename: file });
  return module.exports;
}
function audioFixture() {
  const f = { session: 1, dialogs: [], selections: [], toasts: [], muted: false, changes: 0 };
  const tracks = [0, 1].map(index => ({ index, type: 0, codecMime: 'audio/aac',
    audioSampleRate: 48000, audioChannelCount: 2, bitrate: 128000 }));
  const { PlaybackAudioController } = load('controller/PlaybackAudioController.ets', {
    'libplayer.so': { default: { getMediaInfo: () => ({ tracks }),
      selectAudioTrackAsync: async index => { f.selections.push(index); return true; },
      getState: () => 3, PlayerState: { PLAYING: 3, PAUSED: 5 }, setVolume() {} } },
    '../common/CommonConstants': { CommonConstants: { DURATION: 1, BOTTOM: 1 } },
    '../common/utils/MediaUtils': { getPickerSelectedIndex: index => index },
  }, { $r: key => key });
  f.settings = { audioVolume: 100, audioTrackIndex: 0 };
  f.controller = new PlaybackAudioController(() => ({ showTextPickerDialog: options => f.dialogs.push(options),
    getPromptAction: () => ({ showToast: toast => f.toasts.push(toast) }) }), f.settings, () => false,
    key => key, () => { f.changes++; }, () => f.muted, value => { f.muted = value; },
    () => 100, () => {}, () => f.session,
    async index => { f.selections.push(index); return true; });
  return f;
}
async function testAudioDialogOwnership() {
  for (const session of [2, -1]) {
    const f = audioFixture(); f.controller.selectTrack(); f.session = session;
    f.dialogs[0].onAccept({ index: 1 });
    check(f.selections.length, 0, 'Stale or inactive audio dialogs cannot select a track');
    check(f.changes, 0, 'Stale dialogs do not refresh new media');
    check(f.toasts.length, 0, 'Stale dialogs do not display success');
  }
  const f = audioFixture(); f.controller.selectTrack(); f.dialogs[0].onAccept({ index: 1 });
  check(f.selections, [1], 'The active playback dialog can still select a track');
}

function subtitleFixture() {
  const f = { stats: 0, reads: 0, parses: 0, opens: 0, closes: 0, encoding: '', stat: async () => ({ size: 10 }),
    read: async () => 'subtitle' };
  class Timeline { setCues(cues) { this.cues = cues; } textAt() { return ''; } }
  const { PlaybackSubtitleController } = load('controller/PlaybackSubtitleController.ets', {
    'libplayer.so': { default: { extractEmbeddedSubtitle: async () => undefined } },
    '@kit.ArkTS': { util: { TextDecoder: { create(encoding) { f.encoding = encoding;
      return { decodeWithStream: () => 'subtitle' }; } } } },
    '@kit.BasicServicesKit': {},
    '@kit.CoreFileKit': { fileIo: { OpenMode: { READ_ONLY: 0 }, open() { f.opens++; return { fd: 7 }; },
      stat() { f.stats++; return f.stat(); }, read() { f.reads++; return f.read(); } } },
    './TranscodeFileCloser': { TranscodeFileCloser: { close: async () => { f.closes++; return true; } } },
    '../model/SubtitleModel': { SubtitleTimeline: Timeline, parseSubtitle() {
      f.parses++; return [{ startUs: 0, endUs: 100, text: 'subtitle' }];
    } }
  });
  f.controller = new PlaybackSubtitleController(); return f;
}
async function testSubtitleReadArguments() {
  const f = subtitleFixture();
  check(await f.controller.load('a.srt'), 'a.srt', 'A readable subtitle loads');
  check(f.encoding, 'utf-8', 'Subtitle bytes are decoded as UTF-8');
  f.read = async () => { throw { code: 13900002, message: 'No such file or directory' }; };
  let message = '';
  try { await f.controller.load('b.srt'); } catch (error) { message = error.message; }
  check(message, 'Unable to read subtitle: 13900002: No such file or directory',
    'A failed read reports the stage, code and message');
  check(f.closes, 2, 'The subtitle file is closed after a successful read and after a failed read');
}
async function testSubtitleCancellation() {
  for (const stage of ['stat', 'read']) {
    const f = subtitleFixture(), wait = deferred(); f[stage] = () => wait.promise;
    const loading = f.controller.load('old.srt');
    for (let i = 0; i < 10; i++) { await Promise.resolve(); }
    f.controller.clear(); wait.resolve(stage === 'stat' ? { size: 10 } : 'old subtitle');
    check(await loading, '', stage + ': cancelled subtitle does not complete');
    check(f.reads, stage === 'stat' ? 0 : 1, stage + ': cancellation prevents further file reads');
    check(f.parses, 0, stage + ': cancellation prevents parsing obsolete content');
  }
  const current = subtitleFixture();
  check(await current.controller.load('current.srt'), 'current.srt', 'An active subtitle load still completes');
  check(current.parses, 1, 'An active load parses exactly once');
}

async function testSessionCleanup() {
  for (const rejected of ['play', 'seek', 'setSpeed']) {
    const removed = [], states = [], cleanup = [];
    const session = { on() {}, off(event) {
      removed.push(event); if (event === rejected) { throw Error('injected off failure'); }
    }, setAVMetadata: async () => {}, setLaunchAbility: async () => {}, activate: async () => {},
    setAVPlaybackState: async state => states.push(state.state),
    deactivate: async () => cleanup.push('deactivate'), destroy: async () => cleanup.push('destroy') };
    const { PlaybackSessionController } = load('controller/PlaybackSessionController.ets', {
      '@kit.AVSessionKit': { avSession: { createAVSession: async () => session,
        SkipIntervals: { SECONDS_15: 15 }, PlaybackState: { PLAYBACK_STATE_PLAY: 3, PLAYBACK_STATE_STOP: 4 } } },
      '@kit.AbilityKit': { wantAgent: { OperationType: { START_ABILITIES: 1 },
        WantAgentFlags: { UPDATE_PRESENT_FLAG: 1 }, getWantAgent: async () => ({}) } },
      '../common/utils/Logger': { default: { warn() {}, error() {} } }
    });
    const controller = new PlaybackSessionController();
    await controller.start({ abilityInfo: {} }, { assetId: 'one', title: 'one', durationMs: 100,
      queueTitle: 'queue', hasVideo: true, queueTitles: [], queueIndex: 0 }, {});
    await controller.stop();
    check(removed.length, 9, rejected + ': one failed off does not skip the remaining listeners');
    check(states.at(-1), 4, rejected + ': cleanup still publishes STOP');
    check(cleanup, ['deactivate', 'destroy'], rejected + ': cleanup releases the session');
  }
}

function historyFixture() {
  const f = { saved: '[]', cached: '[]', now: 10000, unavailable: false };
  class HistoryDate extends Date { static now() { return f.now; } }
  const store = { async get() { if (f.unavailable) { throw Error('unavailable'); } return f.saved; },
    async put(key, snapshot) { f.cached = snapshot; }, async flush() { f.saved = f.cached; } };
  const { PlaybackHistoryModel } = load('model/PlaybackHistoryModel.ets', {
    '@kit.ArkData': { preferences: { getPreferences: async () => store } },
    '../common/utils/Logger': { default: { warn() {} } }
  }, { Date: HistoryDate });
  f.history = new PlaybackHistoryModel(); return f;
}
async function testHistorySnapshots() {
  const f = historyFixture(); await f.history.load({});
  await f.history.update('one', 'one', 10, 100);
  const snapshot = f.history.getEntries(); snapshot[0].uri = 'changed'; snapshot[0].positionUs = 90;
  check(f.history.getEntries()[0].uri, 'one', 'A caller cannot change the stored history URI');
  check(f.history.getEntries()[0].positionUs, 10, 'A caller cannot change the stored history position');
  await f.history.update('two', 'two', 20, 100);
  check(JSON.parse(f.saved).find(entry => entry.uri === 'one').positionUs, 10,
    'Later saves retain the original snapshot values');
}

async function testHistoryCompletionRetention() {
  const f = historyFixture();
  f.saved = JSON.stringify(Array.from({ length: 20 }, (_, i) => ({ uri: 'item-' + i,
    title: 'item-' + i, positionUs: 50, durationUs: 100, updatedAt: i + 1 })));
  f.unavailable = true; await f.history.load({}); await f.history.markCompleted('item-0');
  f.now++; await f.history.update('new', 'new', 10, 100);
  f.unavailable = false; await f.history.flush();
  const entries = JSON.parse(f.saved);
  check(entries.length, 20, 'Recovery still respects the history limit');
  check(entries[1]?.uri, 'item-0', 'A recently completed record survives truncation during recovery');
  check(entries[1]?.positionUs, 0, 'Recovery persists the completed position');
  f.now++; await f.history.markCompleted('item-5');
  check(f.history.getEntries()[0].uri, 'item-5', 'Completion refreshes the recent-history order');
  check(JSON.parse(f.saved)[0].uri, 'item-5', 'Saved history and displayed history share the same order');
}

async function testQueueSnapshots() {
  const { TranscodeQualityModel, TranscodeAudioMode } = load('model/TranscodeQualityModel.ets', {},
    { Observed: value => value });
  const { TranscodeQueueModel } = load('model/TranscodeQueueModel.ets', {
    './TranscodeQualityModel': { TranscodeQualityModel, TranscodeAudioMode }
  }, { Observed: value => value });
  const queue = new TranscodeQueueModel(), quality = new TranscodeQualityModel().snapshot();
  quality.codecMode = 1; quality.audioResampler = 1; quality.deepValidation = true;
  const expected = JSON.parse(JSON.stringify(quality));
  const options = { codecIndex: 0, modeIndex: 0, sizeIndex: 0, bitrateIndex: 0,
    encoderCategory: 0, audioMode: 0, audioTrack: 0, resizeMode: 0 };
  queue.add('one', 'one', options, false, 0, 0, quality);
  quality.codecMode = 0; options.codecIndex = 1;
  check(queue.items[0].quality.codecMode, 1, 'Queue owns its quality snapshot after enqueue');
  check(queue.items[0].settings.codecIndex, 0, 'Queue owns its options snapshot after enqueue');
  const input = JSON.parse(JSON.stringify(queue.items[0]));
  const restored = TranscodeQueueModel.validated([input]);
  input.uri = 'changed'; input.settings.codecIndex = 1; input.quality.codecMode = 0;
  check(restored[0].uri, 'one', 'Validated queue does not retain the input record reference');
  check(restored[0].settings.codecIndex, 0, 'Validated queue owns its named settings');
  check(JSON.parse(JSON.stringify(restored[0].quality)), expected, 'All quality settings survive the copy');
}

const SEEK_PREVIEW_FILE = { fd: 1 };
const SEEK_PREVIEW_FILE_SIZE = 100;
const SEEK_PREVIEW_TIME_US = 1000;
const SEEK_PREVIEW_WIDTH = 320;
const SEEK_PREVIEW_HEIGHT = 180;
const RGBA_8888 = 3;

function seekPreviewFixture(elementaryStream = false) {
  const f = { source: 'one', fetches: 0, bindings: 0, systemCreations: 0, events: [], releasedFrames: 0 };
  f.nativeRequests = [];
  f.pixelMaps = [];
  f.closedFiles = [];
  const frame = { release(callback) { f.releasedFrames++; callback?.(); } };
  f.create = async () => generator;
  f.nativeFrame = async () => undefined;
  f.createPixelMap = async () => frame;
  const generator = { set fdSrc(value) { f.bindings++; },
    async fetchFrameByTime() { f.fetches++; return frame; }, async release() { f.events.push('release'); } };
  const fileIo = {
    OpenMode: { READ_ONLY: 0 },
    openSync: () => SEEK_PREVIEW_FILE,
    statSync: () => ({ size: SEEK_PREVIEW_FILE_SIZE }),
    async close(file) {
      f.closedFiles.push(file);
      f.events.push('close');
      await f.close?.();
    }
  };
  const image = {
    PixelMapFormat: { RGBA_8888 },
    createPixelMap(bytes, options) {
      f.pixelMaps.push({ bytes, width: options.size.width, height: options.size.height,
        srcPixelFormat: options.srcPixelFormat, pixelFormat: options.pixelFormat, editable: options.editable });
      f.events.push('convert');
      return f.createPixelMap();
    }
  };
  const logger = { default: { info() {}, error(...args) { f.logged = args.join(' '); } } };
  const taskCoordinator = load('model/MediaTaskCoordinator.ets');
  const activity = load('model/MediaFileActivity.ets', { './MediaTaskCoordinator': taskCoordinator });
  const closer = load('controller/TranscodeFileCloser.ets', {
    '@kit.CoreFileKit': { fileIo },
    '../model/MediaFileActivity': activity,
    '../common/utils/Logger': logger
  });
  const cleanup = load('controller/MediaSourceCleanup.ets', {
    '../model/MediaFileActivity': activity,
    '../common/utils/Logger': logger,
    './TranscodeFileCloser': closer
  });
  f.activity = activity.MediaFileActivity;
  const { SeekPreviewController } = load('controller/SeekPreviewController.ets', {
    '@kit.CoreFileKit': { fileIo },
    '@kit.ImageKit': { image },
    '@kit.MediaKit': { media: { createAVImageGenerator() {
      f.systemCreations++;
      return f.create();
    }, AVImageQueryOptions: { AV_IMAGE_QUERY_CLOSEST_SYNC: 0 } } },
    'libplayer.so': { default: { fetchSeekPreview(...args) {
      f.nativeRequests.push(args);
      f.events.push('decode');
      return f.nativeFrame();
    } } },
    '../common/CommonConstants': { CommonConstants: { DEFAULT_VALUE: 0 } },
    '../common/utils/Logger': logger,
    '../model/MediaFileActivity': activity,
    './MediaSourceCleanup': cleanup
  });
  f.model = { isSeeking: true, hasVideo: true, seekPreviewVisible: true, seekPreviewFailed: false,
    seekPreviewRotation: 0, seekPreviewFrame: undefined };
  f.generator = generator; f.frame = frame;
  f.controller = new SeekPreviewController(f.model, () => f.source,
    () => ({ elementaryStream, video: { rotation: 0, width: 1280, height: 720 } }));
  return f;
}
async function testSeekPreviewCleanupFailure(mode) {
  const f = seekPreviewFixture();
  if (mode === 'seekPreviewCloseFailure') {
    f.close = async () => { throw Error('Close failed'); };
  } else {
    f.generator.release = async () => { f.events.push('release'); throw Error('Release failed'); };
  }
  if (mode === 'seekPreviewReadAndReleaseFailure') {
    f.generator.fetchFrameByTime = async () => { throw { code: 71984 }; };
  }
  await f.controller.fetchSeekPreview(1000, 0, 0);
  await f.controller.fetchSeekPreview(2000, 0, 0);
  check(f.events, mode === 'seekPreviewCloseFailure' ? ['release', 'close'] : ['release'],
    'Release runs once and the borrowed descriptor stays open if release fails');
  check(f.systemCreations, 1, 'The next preview does not open another generator');
  check(f.model.seekPreviewFrame, undefined, 'Cleanup failure discards a generated frame');
  check(f.model.seekPreviewCleanupPending, true, 'The current drag requests an app restart');
  check(f.activity.beginLaunch(), false, 'A new media launch is blocked');
  if (mode === 'seekPreviewReadAndReleaseFailure') {
    assert.match(f.logged, /71984/);
  } else {
    check(f.releasedFrames, 1, 'The discarded frame is released once');
  }
}

async function testSeekPreviewCancellation() {
  for (const action of ['cancel', 'source', 'release-drag']) {
    const f = seekPreviewFixture(), gate = deferred(); f.create = () => gate.promise;
    const loading = f.controller.fetchSeekPreview(1000, 0, 0);
    if (action === 'cancel') { f.controller.cancelSeekPreviewRequest(); }
    else if (action === 'source') { f.source = 'two'; }
    else { f.model.isSeeking = false; }
    gate.resolve(f.generator); await loading;
    check(f.fetches, 0, action + ': obsolete creation does not fetch a frame');
    check(f.bindings, 0, action + ': obsolete creation does not bind the input fd');
    check(f.events, ['release', 'close'], action + ': generator releases before the fd closes');
    check(f.model.seekPreviewFrame, undefined, action + ': obsolete creation does not publish a frame');
  }
  const current = seekPreviewFixture(); await current.controller.fetchSeekPreview(1000, 0, 0);
  check(current.fetches, 1, 'An active drag still fetches one frame');
  check(current.nativeRequests, [], 'Container previews still use the system generator');
  check(current.model.seekPreviewFrame, current.frame, 'An active drag publishes its frame');
  check(current.events, ['release', 'close'], 'Successful preview releases generator and fd');
}

function nativeSeekPreviewFixture() {
  const fixture = seekPreviewFixture(true);
  const width = 4;
  const height = 2;
  const rgbaBytesPerPixel = 4;
  fixture.decoded = { width, height, rgba: new ArrayBuffer(width * height * rgbaBytesPerPixel) };
  fixture.nativeFrame = async () => fixture.decoded;
  return fixture;
}

async function testElementarySeekPreview() {
  const fixture = nativeSeekPreviewFixture();
  await fixture.controller.fetchSeekPreview(SEEK_PREVIEW_TIME_US, 0, 0);

  check(fixture.systemCreations, 0, 'Elementary streams bypass the system generator');
  check(fixture.nativeRequests,
    [[SEEK_PREVIEW_FILE.fd, 0, SEEK_PREVIEW_FILE_SIZE, SEEK_PREVIEW_TIME_US, SEEK_PREVIEW_WIDTH, SEEK_PREVIEW_HEIGHT]],
    'Native preview receives the file range, target time and requested bounds');
  check(fixture.pixelMaps, [{ bytes: fixture.decoded.rgba, width: fixture.decoded.width, height: fixture.decoded.height,
    srcPixelFormat: RGBA_8888, pixelFormat: RGBA_8888, editable: false }],
    'PixelMap conversion reads and writes RGBA at the decoded dimensions');
  check(fixture.model.seekPreviewFrame, fixture.frame, 'The current drag publishes the decoded frame');
  check(fixture.model.seekPreviewFailed, false, 'A decoded frame clears the preview error state');
  check(fixture.events, ['decode', 'convert', 'close'], 'PixelMap conversion follows decoding and the file closes');
  check(fixture.closedFiles, [SEEK_PREVIEW_FILE], 'The preview closes the file it opened exactly once');
}

async function testStaleElementarySeekPreview() {
  const fixture = nativeSeekPreviewFixture();
  const conversionStarted = deferred();
  const conversion = deferred();
  fixture.createPixelMap = () => {
    conversionStarted.resolve();
    return conversion.promise;
  };
  const loading = fixture.controller.fetchSeekPreview(SEEK_PREVIEW_TIME_US, 0, 0);

  await Promise.race([loading, conversionStarted.promise]);
  check(fixture.pixelMaps.length, 1, 'The original drag starts PixelMap conversion');
  fixture.controller.cancelSeekPreviewRequest();
  conversion.resolve(fixture.frame);
  await loading;

  check(fixture.releasedFrames, 1, 'The cancelled drag releases its late PixelMap exactly once');
  check(fixture.model.seekPreviewFrame, undefined, 'A late PixelMap stays out of the view model');
  check(fixture.model.seekPreviewFailed, false, 'A cancelled preview leaves the error indicator hidden');
  check(fixture.closedFiles, [SEEK_PREVIEW_FILE], 'The cancelled preview still closes its file');
}

async function testFailedElementarySeekPreview() {
  const fixture = seekPreviewFixture(true);
  await fixture.controller.fetchSeekPreview(SEEK_PREVIEW_TIME_US, 0, 0);

  check(fixture.model.seekPreviewFrame, undefined, 'An empty decode result leaves the preview frame unset');
  check(fixture.model.seekPreviewFailed, true, 'An empty decode result marks the current preview as failed');
  check(fixture.pixelMaps, [], 'An empty decode result skips PixelMap conversion');
  check(fixture.closedFiles, [SEEK_PREVIEW_FILE], 'The failed preview still closes its file');
}

const cases = { audioDialog: testAudioDialogOwnership, subtitleReadArguments: testSubtitleReadArguments,
  subtitleCancellation: testSubtitleCancellation,
  sessionCleanup: testSessionCleanup, historySnapshots: testHistorySnapshots,
  historyCompletion: testHistoryCompletionRetention, queueSnapshots: testQueueSnapshots,
  seekPreviewCancellation: testSeekPreviewCancellation, elementarySeekPreview: testElementarySeekPreview,
  staleElementarySeekPreview: testStaleElementarySeekPreview,
  failedElementarySeekPreview: testFailedElementarySeekPreview };
const cleanupCases = ['seekPreviewReleaseFailure', 'seekPreviewCloseFailure', 'seekPreviewReadAndReleaseFailure'];
const guard = setTimeout(() => { console.error('Playback review timed out'); process.exit(1); }, 30000);
(async () => {
  const selected = process.argv[3];
  if (cleanupCases.includes(selected)) {
    return await testSeekPreviewCleanupFailure(selected);
  }
  if (!selected) {
    const { spawnSync } = require('node:child_process');
    for (const name of cleanupCases) {
      const result = spawnSync(process.execPath, [__filename, process.argv[2], name],
        { encoding: 'utf8', timeout: 10000 });
      assert.equal(result.status, 0, result.stdout + result.stderr);
    }
  }
  if (selected && !cases[selected]) { throw Error('Unknown case: ' + selected); }
  for (const [name, test] of Object.entries(cases)) {
    if (!selected || selected === name) { await test(); console.info('Playback review passed: ' + name); }
  }
})().catch(error => { console.error(error); process.exitCode = 1; }).finally(() => clearTimeout(guard));
