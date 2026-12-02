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
const pageSource = fs.readFileSync(path.join(sourceRoot, 'pages/Index.ets'), 'utf8');
const newline = String.fromCharCode(10);

function pageMethod(name, source = pageSource) {
  const prefixes = ['  ', '  private ', '  async ', '  private async '].map(prefix => prefix + name + '(');
  const line = source.split(newline).find(item => prefixes.some(prefix => item.startsWith(prefix)));
  assert(line, 'Missing page method: ' + name);
  const start = source.indexOf(line);
  const scanner = ts.createScanner(ts.ScriptTarget.Latest, true, ts.LanguageVariant.Standard, source);
  scanner.setTextPos(start);
  let depth = 0, opened = false;
  for (let token = scanner.scan(); token !== ts.SyntaxKind.EndOfFileToken; token = scanner.scan()) {
    if (token === ts.SyntaxKind.OpenBraceToken) { depth++; opened = true; }
    if (token === ts.SyntaxKind.CloseBraceToken && --depth === 0 && opened) {
      return source.slice(start, scanner.getTextPos());
    }
  }
  throw Error('Unterminated page method: ' + name);
}
function compile(source) {
  const result = ts.transpileModule(source, {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }, reportDiagnostics: true
  });
  assert.equal(result.diagnostics.length, 0);
  return result.outputText;
}
const methods = ['cancelRecordingStartup', 'dismissRecordingSheet', 'isRecordingRequestCurrent', 'prepareRecording',
  'checkIsProfileSupport', 'saveRecorderOutput', 'onPageHide', 'onPageShow', 'aboutToDisappear']
  .map(name => pageMethod(name));
const compiledPage = compile('class RecordingPageFixture {' + newline + methods.join(newline) +
  newline + '} module.exports = RecordingPageFixture;');
function load(relative, mocks) {
  const file = path.join(sourceRoot, relative), module = { exports: {} };
  vm.runInNewContext(compile(fs.readFileSync(file, 'utf8')), { module, exports: module.exports,
    $r: key => key, require(name) { assert(mocks[name], name); return mocks[name]; } }, { filename: file });
  return module.exports;
}
function deferred() {
  let resolve, reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}
function journalFileIo(checkpoint) {
  const files = new Map();
  const handles = new Map();
  let nextFd = 20;
  return {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, TRUNC: 4, NOFOLLOW: 8 },
    async mkdir() {},
    async access(name) { return files.has(name); },
    async lstat(name) {
      const directory = name.endsWith('/media_state');
      if (!directory && !files.has(name)) {
        throw Object.assign(new Error('Missing file'), { code: 13900002 });
      }
      return { isFile: () => !directory, isDirectory: () => directory, isSymbolicLink: () => false,
        size: files.get(name)?.length ?? 0 };
    },
    async readText(name) { return files.get(name); },
    async open(name) {
      const fd = nextFd++;
      handles.set(fd, name);
      files.set(name, '');
      return {
        get fd() {
          if (!handles.has(fd)) { throw Object.assign(new Error('Invalid argument'), { code: 13900020 }); }
          return fd;
        }
      };
    },
    async write(fd, bytes) {
      const name = handles.get(fd);
      files.set(name, files.get(name) + Buffer.from(bytes).toString('utf8'));
      return bytes.byteLength;
    },
    async fsync(fd) { assert.equal(handles.has(fd), true); },
    async close(file) {
      const fd = typeof file === 'number' ? file : file.fd;
      assert.equal(handles.delete(fd), true);
      await checkpoint('journal.close');
    },
    async rename(from, to) {
      files.set(to, files.get(from));
      files.delete(from);
      await checkpoint('journal.rename');
    }
  };
}

function journalFixture(MediaFileActivity, MediaTaskCoordinator, logger, checkpoint) {
  const fileIo = journalFileIo(checkpoint);
  const { MediaFileWriter } = load('model/MediaFileWriter.ets', {
    '@kit.CoreFileKit': { fileIo }, '@kit.ArkTS': { util: { TextEncoder: class {
      encodeInto(text) { return new TextEncoder().encode(text); }
    } } }
  });
  const { TranscodeFileCloser } = load('controller/TranscodeFileCloser.ets', {
    '@kit.CoreFileKit': { fileIo }, '../common/utils/Logger': { default: logger },
    '../model/MediaFileActivity': { MediaFileActivity }
  });
  const { MediaStateFiles } = load('model/MediaStateFiles.ets', {
    '@kit.CoreFileKit': { fileIo }, './MediaFileWriter': { MediaFileWriter },
    './MediaFileActivity': { MediaFileActivity },
    '../controller/TranscodeFileCloser': { TranscodeFileCloser }
  });
  return load('model/MediaSessionStore.ets', {
    './MediaStateFiles': { MediaStateFiles }, './MediaSessionReport': { MediaReports: { parseList: JSON.parse } },
    './MediaTaskCoordinator': { MediaTaskCoordinator },
    '../common/utils/Logger': { default: logger }
  }).MediaSessionStore;
}
function fixture(useRealJournal = false) {
  const f = { events: [], permissions: [], checks: [], pending: new Set(), active: false,
    retainNative: false, fail: '', onRoute: () => {}, hold: undefined, context: { filesDir: '/mock' },
    pictureInPicture: false };
  const logger = { error() {}, warn() {} };
  const { MediaTaskCoordinator } = load('model/MediaTaskCoordinator.ets', {});
  const { MediaFileActivity } = load('model/MediaFileActivity.ets', {
    './MediaTaskCoordinator': { MediaTaskCoordinator }
  });
  async function checkpoint(stage, value) {
    f.events.push({ stage, value });
    if (f.hold?.stage === stage) {
      const gate = f.hold; f.hold = undefined; gate.entered.resolve(); await gate.release.promise;
    }
    if (f.fail === stage) { f.fail = ''; throw Error('injected ' + stage); }
  }
  const { RecordingFileCloser } = load('controller/RecordingFileCloser.ets', {
    '@kit.CoreFileKit': { fileIo: { close: fd => checkpoint('close', fd) } },
    '../common/utils/Logger': { default: logger }
  });
  const mediaSessionStore = useRealJournal ? journalFixture(MediaFileActivity, MediaTaskCoordinator, logger, checkpoint) : {
    async begin(context, lease) { f.pending.add(lease.id); await checkpoint('begin', lease.id); },
    async finish(context, id) { await checkpoint('finish', id); f.pending.delete(id); }
  };
  const { RecorderLaunchController } = load('controller/RecorderLaunchController.ets', {
    './RecordingFileCloser': { RecordingFileCloser },
    '../common/LocalizedText': { LocalizedText: { get: key => key } },
    '@kit.CoreFileKit': { fileIo: { close: fd => checkpoint('close', fd) } },
    'librecorder.so': { default: { getDiagnostics: () => ({ active: f.active }), async stopEndNative() {
      await checkpoint('stop'); if (!f.retainNative) { f.active = false; }
    } } },
    '../model/CameraDataModel': {},
    './RecorderOutputController': { RecorderOutputController: { async open(context, data) {
      await checkpoint('open');
      data.outputUri = 'gallery://primary'; data.secondaryOutputUri = 'gallery://secondary';
      data.outputfd = 11; data.secondaryOutputfd = 12; f.active = true;
      await checkpoint('init');
    }, async discardUnstarted(context, data) {
      await checkpoint('discard', [data.outputUri, data.secondaryOutputUri]);
      assert.equal(data.outputfd, -1);
      assert.equal(data.secondaryOutputfd, -1);
      return true;
    } } },
    '../common/utils/Logger': { default: logger },
    '@kit.BasicServicesKit': { deviceInfo: { sdkApiVersion: 26 } },
    '../model/ConfigurationFeedback': { ConfigurationFeedback: { recordingConstraint: () => '' } },
    '../model/MediaFileActivity': { MediaFileActivity }, '../model/MediaTaskCoordinator': { MediaTaskCoordinator },
    '../model/MediaSessionStore': { MediaSessionStore: mediaSessionStore }
  });
  const controller = new RecorderLaunchController();
  const ui = { getHostContext: () => f.context, getPromptAction: () => ({
    showToast: value => f.events.push({ stage: 'toast', value })
  }), getRouter: () => ({ async pushUrl(value) { f.onRoute(); await checkpoint('route', value); } }) };
  const module = { exports: {} };
  const noOp = () => {};
  vm.runInNewContext(compiledPage, { module, MediaFileActivity, Logger: logger, TAG: 'RecordingPageTest',
    $r: key => key, Const: { DURATION: 1, BOTTOM: 1 }, AppStorage: { get: () => '', delete: noOp },
    requestRecordPermissions(context, audio) {
      const gate = deferred(); f.permissions.push({ ...gate, audio }); return gate.promise;
    }, RecorderCapabilityController: { check() {
      const gate = deferred(); f.checks.push(gate); return gate.promise;
    } }, player: { PlayerState: { IDLE: 0, PLAYING: 3, PAUSED: 6 } }, clearTimeout: noOp });
  const page = new module.exports();
  Object.assign(page, { pageActive: true, recordingPageVisible: true, recordingRequestRevision: 0,
    isPreparingRecording: false, isSavingRecording: false, isShow: false, configurationController: {},
    cameraData: { recordAudio: true, outputfd: -1, secondaryOutputfd: -1 }, recordingHistoryRevision: 0,
    getUIContext: () => ui, recorderLaunch: controller,
    isPictureInPictureHoldingPlayback: () => f.pictureInPicture, persistPlaybackProgress: async () => {},
    stopPictureInPicture: async () => {},
    playbackFlow: { leave: noOp }, playbackSources: { cancelSelection: noOp }, transcodeModel: { dispose: noOp },
    seekRequests: { cancel: noOp }, playbackSessionController: { stop: async () => {} }, stopPlayback: async () => {},
    clearPlaybackControlsTimer: noOp, stopPlaybackInfoUpdates: noOp, resetPlaybackProgress: noOp,
    clearSubtitle: noOp, resetAbLoop: noOp, playbackViewModel: { state: 0, positionUs: 0, durationUs: 0 } });
  return Object.assign(f, { page, controller, ui, coordinator: MediaTaskCoordinator, activity: MediaFileActivity,
    mediaSessionStore,
    block(stage) { const gate = { stage, entered: deferred(), release: deferred() }; f.hold = gate; return gate; },
    count: stage => f.events.filter(event => event.stage === stage).length,
    show() { page.pageActive = true; page.onPageShow(); },
    async authorize() { const task = page.prepareRecording(); f.permissions.at(-1).resolve(true); await task; },
    async save() { const task = page.saveRecorderOutput(); f.checks.at(-1).resolve('supported'); await task; }
  });
}

async function testRecordingJournalClosesBeforeNativeInit() {
  const f = fixture(true);
  assert.equal(await f.controller.launch(f.ui, f.page.cameraData), true,
    'A closed state File must not prevent entering native recording');
  assert.deepEqual(f.events.map(event => event.stage), ['journal.close', 'journal.rename', 'open', 'init', 'route']);
  const pending = await f.mediaSessionStore.pending(f.context);
  assert.equal(pending.length, 1);
  assert.equal(pending[0].operation, 'recording');
  await f.mediaSessionStore.finish(f.context, pending[0].id);
  assert.deepEqual(f.events.slice(-2).map(event => event.stage), ['journal.close', 'journal.rename']);
  assert.equal((await f.mediaSessionStore.pending(f.context)).length, 0);
  console.info('Recording journal: closed state files are published before initialization and after retirement');
}
async function testPermissions() {
  for (const hook of ['onPageHide', 'aboutToDisappear']) {
    for (const granted of [true, false]) {
      for (const reenter of [true, false]) {
        const f = fixture(), p = f.page;
        const old = p.prepareRecording(); await p.prepareRecording();
        assert.equal(f.permissions.length, 1, 'Repeated starts share the pending authorization');
        p[hook]();
        if (reenter) { f.show(); await p.prepareRecording(); }
        assert.equal(f.permissions.length, 1, 'Returning does not start a second authorization concurrently');
        f.permissions[0].resolve(granted); await old;
        assert.equal(p.isShow, false, 'Old authorization cannot open the sheet');
        assert.equal(f.count('toast'), 0, 'Old denial cannot display a prompt');
        assert.equal(p.isPreparingRecording, false, 'Settled authorization releases the request guard');
        if (reenter) {
          const current = p.prepareRecording(); f.permissions[1].resolve(true); await current;
          assert.equal(p.isShow, true);
        }
      }
    }
  }
  const denied = fixture(), request = denied.page.prepareRecording();
  denied.permissions[0].resolve(false); await request;
  assert.equal(denied.count('toast'), 1, 'Current denial still explains the missing permission');
  await denied.authorize();
  assert.equal(denied.page.isShow, true);
  await denied.page.prepareRecording();
  assert.equal(denied.permissions.length, 2, 'An open sheet cannot start another authorization');
  const pip = fixture(); pip.pictureInPicture = true;
  const pending = pip.page.prepareRecording(); pip.page.aboutToDisappear();
  pip.permissions[0].resolve(true); await pending;
  assert.equal(pip.page.isShow, false, 'PiP retention does not retain recording authorization');
  console.info('Recording page: permission deduplication, stale grant/denial, page re-entry and PiP cancellation passed');
}
function assertReleased(f) {
  assert.equal(f.coordinator.busy(), false, 'Cancelled startup releases its lease');
  assert.equal(f.pending.size, 0, 'Cancelled startup removes its pending record');
  assert.equal(f.page.cameraData.outputfd, -1);
  assert.equal(f.page.cameraData.secondaryOutputfd, -1);
  assert.equal(f.controller.launching, false);
  assert.equal(f.activity.beginCleanup(), true, 'The launch gate reopens after cleanup');
  f.activity.endCleanup();
}
async function testSaveCancellation() {
  for (const reject of [false, true]) {
    const f = fixture(); await f.authorize();
    const task = f.page.saveRecorderOutput(); await f.page.saveRecorderOutput();
    assert.equal(f.checks.length, 1, 'Repeated saves do not start more capability queries');
    f.page.onPageHide(); f.show();
    await f.page.saveRecorderOutput();
    assert.equal(f.checks.length, 1, 'An in-flight save cannot be duplicated after re-entry');
    if (reject) { f.checks[0].reject(Error('late capability failure')); } else { f.checks[0].resolve('supported'); }
    await task;
    assert.equal(f.count('begin'), 0); assert.equal(f.count('toast'), 0);
  }
  for (const stage of ['begin', 'open', 'init']) {
    for (const reject of [false, true]) {
      const f = fixture(); await f.authorize(); const gate = f.block(stage);
      const task = f.page.saveRecorderOutput(); f.checks[0].resolve('supported'); await gate.entered.promise;
      f.page.onPageHide(); f.show();
      await f.page.saveRecorderOutput();
      assert.equal(f.count('begin'), 1, 'A repeated request cannot bypass active initialization');
      assert.equal(f.coordinator.busy(), true, 'Cancellation waits for outstanding initialization');
      assert.equal(f.count('close'), 0, 'Descriptors stay open while Native may still use them');
      if (reject) { f.fail = stage; }
      gate.release.resolve(); await task;
      assert.equal(f.count('route'), 0, stage + '/cancelled startup does not navigate');
      assert.equal(f.count('toast'), 1, 'Only the current capability result was shown');
      const initialized = stage === 'init' || (stage === 'open' && !reject);
      assert.equal(f.count('stop'), initialized ? 1 : 0);
      assert.equal(f.count('close'), initialized ? 2 : 0);
      if (initialized) {
        assert(f.events.findIndex(event => event.stage === 'stop') < f.events.findIndex(event => event.stage === 'close'),
          'Native shutdown precedes descriptor closure');
      }
      assertReleased(f);
      await f.authorize(); await f.save();
      assert.equal(f.count('route'), 1, 'A new request works after cancelled cleanup');
    }
  }
  const kept = fixture(); await kept.authorize(); const gate = kept.block('init');
  const saving = kept.page.saveRecorderOutput(); kept.checks[0].resolve('supported'); await gate.entered.promise;
  kept.retainNative = true; kept.fail = 'stop'; kept.page.onPageHide(); gate.release.resolve(); await saving;
  assert.equal(kept.count('close'), 0, 'Failed Native shutdown keeps descriptors alive');
  assert.equal(kept.coordinator.busy(), true, 'Unreleased Native retains its lease');
  assert.equal(kept.pending.size, 1);
  console.info('Recording startup: capability cancellation, delayed initialization, stop-before-close, lease cleanup and retry passed');
}
async function testHandoff() {
  const normal = fixture(); await normal.authorize();
  const gate = normal.block('route'); normal.onRoute = () => normal.page.onPageHide();
  const task = normal.page.saveRecorderOutput(); normal.checks[0].resolve('supported'); await gate.entered.promise;
  gate.release.resolve(); await task;
  assert.equal(normal.count('route'), 1); assert.equal(normal.count('stop'), 0); assert.equal(normal.count('close'), 0);
  assert.equal(normal.coordinator.busy(), true, 'Successful routing transfers resources to the recording page');
  assert.equal(normal.pending.size, 1); assert.equal(normal.page.isShow, false);
  const failed = fixture(); await failed.authorize(); failed.fail = 'route';
  failed.onRoute = () => failed.page.onPageHide(); await failed.save();
  assert.equal(failed.count('stop'), 1); assert.equal(failed.count('close'), 2); assertReleased(failed);
  const current = fixture(); current.fail = 'init'; await current.authorize(); await current.save();
  assert.equal(current.count('toast'), 2, 'Current startup failures still display an error'); assertReleased(current);
  const segment = fixture();
  assert.equal(await segment.controller.launch(segment.ui, segment.page.cameraData, false), true);
  assert.equal(segment.count('route'), 0); assert.equal(segment.count('stop'), 0);
  assert.equal(segment.coordinator.busy(), true, 'Segment initialization still transfers resources without routing');
  console.info('Recording startup: close rejection retains descriptor, lease and pending journal');
  const closeFailed = fixture(); await closeFailed.authorize(); closeFailed.fail = 'route';
  closeFailed.onRoute = () => { closeFailed.fail = 'close'; throw Error('route failed'); };
  await closeFailed.save();
  assert.equal(closeFailed.count('discard'), 0, 'Unknown closure retains the assets');
  assert.equal(closeFailed.page.cameraData.outputfd, 11);
  assert.equal(closeFailed.page.cameraData.secondaryOutputfd, -1);
  assert.equal(closeFailed.coordinator.busy(), true);
  assert.equal(closeFailed.coordinator.currentPhase(), 'cancelling');
  assert.equal(closeFailed.pending.size, 1);
  assert.equal(closeFailed.count('finish'), 0);
  console.info('Recording startup: route success/failure, page-hide handoff, current errors and segment initialization passed');
}
async function testSheetDismissal() {
  for (const reason of [0, 1, 2, 3]) {
    for (const stage of ['capability', 'begin', 'init']) {
      const f = fixture(); await f.authorize();
      const gate = stage === 'capability' ? undefined : f.block(stage);
      const task = f.page.saveRecorderOutput();
      if (gate) { f.checks[0].resolve('supported'); await gate.entered.promise; }
      let dismissed = 0;
      f.page.dismissRecordingSheet({ reason, dismiss() { dismissed++; } });
      assert.equal(dismissed, 1, 'Interactive dismissal is acknowledged once');
      assert.equal(f.page.isShow, false, 'Dismissal closes the save sheet');
      assert.equal(f.page.isSavingRecording, true, 'Initialization retains its guard until settled');
      if (gate) { gate.release.resolve(); } else { f.checks[0].resolve('supported'); }
      await task;
      assert.equal(f.count('route'), 0, 'Dismissal during ' + stage + ' cancels navigation');
      assert.equal(f.count('stop'), stage === 'init' ? 1 : 0);
      assert.equal(f.count('close'), stage === 'init' ? 2 : 0);
      assertReleased(f);
      await f.authorize(); await f.save();
      assert.equal(f.count('route'), 1, 'A new recording can start after sheet cancellation');
    }
  }
  const rejected = fixture(); await rejected.authorize();
  const task = rejected.page.saveRecorderOutput();
  rejected.page.dismissRecordingSheet({ reason: 0, dismiss() {} });
  rejected.checks[0].reject(Error('late capability error')); await task;
  assert.equal(rejected.count('toast'), 0, 'Dismissed requests do not display stale capability errors');
  console.info('Recording sheet: interactive dismissal cancels capability/init waits, releases resources and allows retry passed');
}

function cameraFixture(stopFailures) {
  const events = [], opening = deferred(), warnings = [];
  const profile = { size: { width: 1280, height: 720 }, frameRateRange: { min: 30, max: 30 } };
  const output = {
    start: async () => events.push('output.start'),
    async stop() {
      events.push('output.stop');
      if (stopFailures?.output !== undefined) { throw stopFailures.output; }
    },
    async release() {
      events.push('output.release');
      if (stopFailures?.outputRelease !== undefined) { throw stopFailures.outputRelease; }
    },
    on: () => events.push('output.on'),
    off: () => events.push('output.off')
  };
  const preview = { release: async () => events.push('preview.release') };
  const input = { async open() { events.push('input.open'); await opening.promise; },
    close: async () => events.push('input.close') };
  const session = {
    beginConfig() {}, addInput() {}, addOutput() {}, isVideoStabilizationModeSupported: () => false,
    getSupportedColorSpaces: () => [0], getActiveColorSpace: () => 0, setColorSpace() {},
    async commitConfig() {}, async start() {},
    async stop() {
      events.push('session.stop');
      if (stopFailures?.session !== undefined) { throw stopFailures.session; }
    },
    async release() {
      events.push('session.release');
      if (stopFailures?.release !== undefined) { throw stopFailures.release; }
    }
  };
  const manager = {
    getSupportedCameras: () => [{}], getSupportedSceneModes: () => [0],
    createVideoOutput() { events.push('output.create'); return output; },
    createPreviewOutput() { events.push('preview.create'); return preview; },
    createCameraInput() { events.push('input.create'); return input; },
    createSession() {
      assert.notEqual(stopFailures, undefined, 'A closing camera cannot create a session');
      return session;
    }
  };
  const { CameraSessionController } = load('controller/CameraSessionController.ets', {
    '@kit.CameraKit': { camera: { SceneMode: { NORMAL_VIDEO: 0 }, getCameraManager() {
      events.push('manager'); return manager;
      }, VideoStabilizationMode: { OFF: 0, AUTO: 1 } } },
    '@kit.ArkGraphics2D': { colorSpaceManager: { ColorSpace: { BT709_LIMIT: 0 } } }, '../model/CameraDataModel': {},
    '../common/utils/CameraCheck': { previewProfileCameraCheck: () => profile,
      encoderProfileCameraCheck: () => profile }, '../common/CommonConstants': { CommonConstants: {} },
    '../common/LocalizedText': { LocalizedText: { get: key => key } },
    '../common/utils/Logger': { default: { warn(tag, message) { warnings.push({ tag, message }); } } }
  });
  return { controller: new CameraSessionController(), events, opening, warnings,
    ui: { getHostContext: () => ({}) }, data: { bufferInput: false, outputId: 'output' } };
}
async function testClosedCamera() {
  for (const action of ['stop', 'release', 'releasing']) {
    const f = cameraFixture(), c = f.controller;
    let closing;
    if (action === 'stop') { await c.stop(() => {}); }
    else if (action === 'release') { await c.release(); }
    else { closing = c.release(); }
    await assert.rejects(() => c.prepare(f.ui, f.data, 'preview'), /Camera is closing/);
    await closing; await c.release();
    assert.deepEqual(f.events, [], action + ': a late prepare must not touch the camera manager');
    assert.equal(c.input, undefined); assert.equal(c.preview, undefined); assert.equal(c.output, undefined);
  }
  for (const action of ['stop', 'release']) {
    const f = cameraFixture(), c = f.controller;
    const preparing = c.prepare(f.ui, f.data, 'preview');
    const closing = action === 'stop' ? c.stop(() => {}) : c.release();
    await assert.rejects(() => c.prepare(f.ui, f.data, 'late'), /Camera is closing/);
    assert.equal(f.events.includes('input.close'), false, 'Existing preparation settles before cleanup');
    f.opening.resolve(); await preparing; await closing; await c.release();
    assert.equal(f.events.filter(item => item === 'manager').length, 1);
    assert.equal(f.events.filter(item => item === 'input.close').length, 1);
    assert.equal(f.events.filter(item => item === 'preview.release').length, 1);
    assert.equal(f.events.filter(item => item === 'output.release').length, 1);
  }
  console.info('Camera lifecycle: prepare after stop/release and during cleanup touches no new resources passed');
}

async function testCameraStopFallback() {
  const outputError = Object.assign(new Error('Injected video output stop failure'), { code: 7400201 });
  const sessionError = Object.assign(new Error('Injected video session stop failure'), { code: 7400103 });
  for (const stopError of [sessionError, undefined]) {
    const f = cameraFixture({ output: outputError, session: stopError });
    const camera = f.controller;
    const prepared = camera.prepare(f.ui, f.data, 'preview');
    f.opening.resolve();
    await prepared;
    await camera.start();
    await assert.rejects(() => camera.stop(() => {}), error => {
      assert.equal(error, outputError, 'Stop preserves the original output error after attempting session stop');
      return true;
    });
    assert.deepEqual(f.events.slice(-3), ['output.on', 'output.stop', 'session.stop']);
    assert.equal(f.warnings.some(entry => entry.message.includes(String(outputError.code))), true);
    assert.equal(f.warnings.some(entry => entry.message.includes(String(sessionError.code))), stopError !== undefined);
    const released = camera.release();
    assert.equal(camera.release(), released, 'Stop failure cleanup is shared by concurrent release callers');
    assert.equal((await released).feedStopped, true);
    assert.deepEqual(f.events.slice(-6), [
      'session.stop', 'input.close', 'preview.release', 'output.off', 'output.release', 'session.release'
    ]);
  }
  console.info('Camera stop: retained output failure and released resources after fallback success and failure');
}
async function testLateRecorderLoad() {
  const source = fs.readFileSync(path.join(sourceRoot, 'recorder/pages/Recorder.ets'), 'utf8');
  const methods = ['prepare', 'start'].map(name => pageMethod(name, source)).join(newline);
  const compiled = compile('class RecorderPageFixture {' + newline + methods +
    newline + '} module.exports = RecorderPageFixture;');
  for (const ended of [true, false]) {
    for (const rejected of [true, false]) {
      const gate = deferred(), events = [], module = { exports: {} };
      vm.runInNewContext(compiled, { module, RecordingPhase: { READY: 1 },
        LocalizedText: { get: key => key }, $r: key => key, Logger: { error() {} } });
      const p = new module.exports();
      Object.assign(p, { ending: false, canNavigate: true, phase: 1, data: { bufferInput: true },
        camera: { prepare() { events.push('prepare'); return gate.promise; } },
        session: { phase: 1, bindCameraInput: () => events.push('bind'), ready: () => events.push('ready'),
          mark: () => events.push('mark') },
        previewController: { getXComponentSurfaceId: () => 'preview' },
        getUIContext: () => ({ getPromptAction: () => ({ showToast: () => events.push('toast') }) }),
        finish: async () => events.push('finish'), beginCapture: async () => events.push('capture') });
      if (ended) { p.ending = true; } else { p.canNavigate = false; }
      await p.prepare(); await p.start();
      assert.deepEqual(events, [], 'Late onLoad/start is ignored after finish or hiding');
      p.ending = false; p.canNavigate = true;
      const preparing = p.prepare();
      if (ended) { p.ending = true; } else { p.canNavigate = false; }
      if (rejected) { gate.reject(Error('late camera failure')); } else { gate.resolve(); }
      await preparing;
      assert.deepEqual(events, ['bind', 'prepare'], 'Bind the input before starting camera preparation');
    }
  }
  console.info('Recorder page: late onLoad/start and delayed camera success/failure after exit passed');
}

async function testCameraReleaseFailure() {
  const releaseError = Object.assign(new Error('Injected session release failure'), { code: 7400201 });
  const f = cameraFixture({ release: releaseError });
  const camera = f.controller;
  const prepared = camera.prepare(f.ui, f.data, 'preview');
  f.opening.resolve();
  await prepared;
  const result = await camera.release();
  assert.equal(result.feedStopped, true);
  assert.equal(result.failures.length, 1);
  assert.equal(result.failures[0].stage, 'session.release');
  assert.equal(result.failures[0].code, releaseError.code);
  assert.equal(result.failures[0].releaseUnconfirmed, true);
  assert.equal(await camera.release(), result);
  assert.equal(f.events.filter(stage => stage === 'session.release').length, 1);
  assert.equal(f.warnings.some(entry => entry.message.includes(String(releaseError.code))), true);
}

async function testCameraFeedUnconfirmed() {
  const error = Object.assign(new Error('Injected camera cleanup failure'), { code: 7400201 });
  const f = cameraFixture({ output: error, session: error, outputRelease: error, release: error });
  const prepared = f.controller.prepare(f.ui, f.data, 'preview');
  f.opening.resolve();
  await prepared;
  await f.controller.start();
  await assert.rejects(f.controller.stop(() => {}), failure => failure === error);
  const result = await f.controller.release();
  assert.equal(result.feedStopped, false);
  assert.deepEqual(Array.from(result.failures, failure => failure.stage),
    ['session.stop', 'output.release', 'session.release']);
}

async function testCameraStopAndFrameTimers() {
  const source = fs.readFileSync(path.join(sourceRoot, 'recorder/pages/Recorder.ets'), 'utf8');
  const compiled = compile('class RecorderPageFixture {' + pageMethod('stopCamera', source) +
    newline + '} module.exports = RecorderPageFixture;');
  for (const earlyFrame of [true, false]) {
    const cameraStop = deferred(), timers = new Map(), events = [], module = { exports: {} };
    let nextTimer = 0, frameEnd, stopped = false;
    vm.runInNewContext(compiled, { module, LocalizedText: { get: key => key }, $r: key => key,
      CAMERA_STOP_NOTICE_MS: 5000, CAMERA_FRAME_END_WAIT_MS: 5000,
      setTimeout(callback) { timers.set(++nextTimer, callback); return nextTimer; },
      clearTimeout(id) { timers.delete(id); } });
    const page = new module.exports();
    page.session = { mark: stage => events.push(stage) };
    page.camera = { stop(listener) { frameEnd = listener; return cameraStop.promise; } };
    page.compact = 'previous status';
    const stopping = page.stopCamera().then(() => { stopped = true; });
    if (earlyFrame) { frameEnd(); }
    timers.get(1)();
    assert.equal(stopped, false);
    assert.equal(page.compact, 'app.string.recorder_waiting_camera_stop');
    cameraStop.resolve(true);
    await new Promise(resolve => setImmediate(resolve));
    if (!earlyFrame) {
      assert.equal(page.compact, 'app.string.recorder_waiting_camera_frame');
      timers.get(2)();
      frameEnd();
    }
    await stopping;
    assert.deepEqual(events, earlyFrame ? ['camera.frame_end', 'camera.stop_timeout'] :
      ['camera.stop_timeout', 'camera.frame_end_timeout']);
    assert.equal(page.compact, 'previous status');
    assert.equal(timers.size, 0);
  }
}

async function testFinalizeFailurePrompt() {
  const source = fs.readFileSync(path.join(sourceRoot, 'recorder/pages/Recorder.ets'), 'utf8');
  const start = source.indexOf('  private async finalize():');
  const end = source.indexOf('  build() {', start);
  assert.ok(start >= 0 && end > start, 'Find finalization and navigation methods');
  const methods = source.slice(start, end);
  const compiled = compile('class RecorderPageFixture {' + newline + methods +
    newline + '} module.exports = RecorderPageFixture;');
  const events = [];
  const module = { exports: {} };
  vm.runInNewContext(compiled, { module, RecordingPhase: { FINISHED: 5, FAILED: 6 },
    LocalizedText: { get: key => key }, $r: key => key, Logger: { error: () => events.push('log') } });
  const page = new module.exports();
  Object.assign(page, { canNavigate: true, navigating: false, data: { recordingGroupId: 'group' },
    showResultOnFinish: true, segments: { result: () => undefined }, session: { nativeReleaseUnconfirmed: true },
    finalizeSegment: async () => { throw Error('Native recorder release was not confirmed'); },
    getUIContext: () => ({ getRouter: () => ({ back: () => events.push('back'),
      replaceUrl: () => { events.push('result'); return Promise.resolve(); } }),
      getPromptAction: () => ({ showToast: options => events.push(options.message) }) }) });
  await page.finalize();
  assert.deepEqual(events, ['log', 'app.string.recorder_native_release_unconfirmed', 'back']);
  console.info('Recording page: unconfirmed Native release remains visible during navigation');
}

const completionGuard = setTimeout(() => { console.error('Recording lifecycle tests did not finish'); process.exit(1); }, 30_000);
(async () => {
  await testPermissions(); await testSaveCancellation(); await testHandoff();
  await testRecordingJournalClosesBeforeNativeInit();
  await testSheetDismissal(); await testClosedCamera(); await testCameraStopFallback(); await testLateRecorderLoad();
  await testCameraReleaseFailure();
  await testCameraFeedUnconfirmed();
  await testCameraStopAndFrameTimers();
  await testFinalizeFailurePrompt();
})()
  .catch(error => { console.error(error); process.exitCode = 1; }).finally(() => clearTimeout(completionGuard));
