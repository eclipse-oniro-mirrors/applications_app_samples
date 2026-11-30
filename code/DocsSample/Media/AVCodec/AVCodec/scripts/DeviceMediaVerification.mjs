/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { existsSync, mkdirSync, mkdtempSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { createHash, randomUUID } from 'node:crypto';
import { runVerification } from './VerificationRunner.mjs';

const cases = [
  { file: '4_h264_yuv420.mp4', frames: 60, tailUs: 2360000 },
  { file: '5.h264_yuv422.mp4', frames: 81, tailUs: 5333333 },
  { file: '37.dvvideo.avi', frames: 125, tailUs: 4960000 },
  { file: '3.h263.avi', frames: 63 },
  { file: '30.rawvideo.avi', frames: 30, tailUs: 966666 },
  { file: '14_mpeg2video.m2v', frames: 604, tailUs: 10050000 },
  { file: '36_mpeg4_part2.m4v', frames: 604, tailUs: 10050000 },
];
const modes = [['async', 'surface'], ['sync', 'buffer']];
const toolTimeoutMs = 60_000;
const devicePlaybackLimitSeconds = 75;
const replayRounds = 2;
const replayFixture = '3.h263.avi';
const probeName = 'DevicePlaybackProbe';
const playerLibraryNames = ['libplayer.so', 'libc++_shared.so'];
const resultLine = new RegExp('^MEDIA_RESULT round=(\\d+) complete=(\\d+) output=(\\d+) rendered=(\\d+)' +
  ' acquired=(\\d+) position_us=(-?\\d+) dropped=(\\d+) audio=(\\d+) software_fallback=([01])\\r?$', 'gm');
const startedLine = /^MEDIA_STARTED (\d+\.\d+)\r?$/m;
const finishedLine = /^MEDIA_FINISHED (\d+\.\d+) exit=(\d+)\r?$/m;

export function readMediaResult(log, fixture, repeat = false) {
  const expectedRounds = repeat ? replayRounds : 1;
  const rows = [...log.matchAll(resultLine)];
  if (rows.length !== expectedRounds) { throw new Error('Expected ' + expectedRounds + ' complete playback results'); }
  const rounds = rows.map((line, index) => {
    const [round, complete, output, rendered, acquired, positionUs, dropped, audio, softwareFallback] =
      line.slice(1).map(Number);
    if (round !== index + 1 || complete !== 1 || output !== fixture.frames || rendered !== fixture.frames ||
        acquired !== fixture.frames || dropped !== 0 || (repeat && audio <= 0) ||
        (fixture.tailUs !== undefined && positionUs !== fixture.tailUs)) {
      throw new Error('Unexpected playback metrics: ' + line[0]);
    }
    return { round, output, rendered, acquired, positionUs, dropped, audio, softwareFallback: softwareFallback === 1 };
  });
  return repeat ? { rounds } : rounds[0];
}

function selectFixtures(directory, filename) {
  const names = filename ? new Set(filename.split(',')) : undefined;
  const selected = names ? cases.filter(item => names.has(item.file)) : cases;
  if (names && selected.length !== names.size) { throw new Error('Unknown media fixture in: ' + filename); }
  for (const item of selected) {
    const source = path.join(directory, item.file);
    const stat = statSync(source, { throwIfNoEntry: false });
    if (!stat?.isFile() || stat.size === 0) { throw new Error('Missing or empty media fixture: ' + source); }
  }
  return selected;
}

async function buildProbe(root, sdk, libraries, directory) {
  const cpp = path.join(root, 'entry/src/main/cpp');
  const native = path.join(sdk, 'native');
  const compiler = path.join(native, 'llvm/bin', process.platform === 'win32' ? 'clang++.exe' : 'clang++');
  const includes = ['common', 'common/dfx/error', 'common/dfx/log', 'capabilities/include', 'render/include',
    'sample/player', 'sample/player/core', 'sample/player/sync'].map(part => '-I' + path.join(cpp, part));
  const executable = path.join(directory, probeName);
  await runVerification(compiler, ['--target=aarch64-linux-ohos', '--sysroot=' + path.join(native, 'sysroot'),
    '-std=c++17', '-Wall', '-Wextra', '-Werror', ...includes,
    path.join(root, 'tests/native/DevicePlaybackProbe.cpp'), '-L' + libraries,
    '-Wl,--allow-shlib-undefined', '-lplayer', '-lnative_image', '-lnative_window', '-o', executable],
  { cwd: root, label: 'compile-media-probe', logDirectory: directory, timeoutMs: toolTimeoutMs });
  return executable;
}

async function archiveCodecLogs(hdc, label, output, failure, limit) {
  const begin = output.match(startedLine)?.[1];
  if (begin === undefined) {
    failure.codecLogError = 'Device start timestamp unavailable';
    return;
  }
  const startTime = Number(begin);
  const finish = output.match(finishedLine)?.[1];
  const endTime = finish === undefined ? startTime + limit : Number(finish);
  try {
    const log = await hdc(['shell', 'hilog', '-x', '-v', 'epoch', '-D', '0xD002B30'],
      label + '-codec', toolTimeoutMs, true);
    const serviceLines = readFileSync(log, 'utf8').split(/\r?\n/).filter(line => {
      const stamp = line.match(/^(\d+\.\d+)\s+\d+\s+\d+\s+[DIWEF] \S+\/av_codec_service\//);
      return stamp !== null && Number(stamp[1]) >= startTime && Number(stamp[1]) <= endTime;
    });
    writeFileSync(log, serviceLines.length > 0 ? serviceLines.join('\n') + '\n' : '');
    failure.codecLog = path.basename(log);
    if (serviceLines.length === 0) {
      failure.codecLogError = 'No AVCodec service records in the case interval';
    }
  } catch (error) {
    failure.codecLogError = error.message;
  }
}

async function runFixture(hdc, directory, remote, fixture, mode, report, repeat = false) {
  const [sync, surface] = mode;
  const label = fixture.file + '-' + sync + '-' + surface + (repeat ? '-replay' : '');
  const limit = devicePlaybackLimitSeconds * (repeat ? replayRounds : 1);
  const command = 'cd ' + remote + " || exit 1; printf 'MEDIA_STARTED %s\\n' \"$(date +%s.%3N)\"; " +
    'LD_LIBRARY_PATH=. timeout ' + limit + ' ./' +
    probeName + ' ' + fixture.file + ' ' + sync + ' ' + surface + (repeat ? ' replay' : '') +
    "; result=$?; printf 'MEDIA_FINISHED %s exit=%s\\n' \"$(date +%s.%3N)\" \"$result\"";
  const logName = label + '.log';
  const logPath = path.join(directory, logName);
  let output = '';
  try {
    await hdc(['shell', command], label, (limit + 10) * 1000);
    output = readFileSync(logPath, 'utf8');
    const exit = output.match(finishedLine)?.[2];
    if (exit !== '0') {
      throw new Error(exit === undefined ? 'Missing device exit status' : 'Playback probe exited with ' + exit);
    }
    report.cases.push({ case: label, pass: true, log: logName, ...readMediaResult(output, fixture, repeat) });
  } catch (error) {
    if (!output && existsSync(logPath)) {
      output = readFileSync(logPath, 'utf8');
    }
    const result = output.match(/failure_stage=([^\s]+) failure_code=(-?\d+)/);
    const failure = { case: label, pass: false, log: logName, failureStage: result?.[1],
      failureCode: result ? Number(result[2]) : undefined, detail: error.message };
    await archiveCodecLogs(hdc, label, output, failure, limit);
    report.cases.push(failure);
  }
}

async function stagePlayerLibraries(root, sdk, libraries, directory) {
  let sha256;
  for (const name of playerLibraryNames) {
    const data = readFileSync(path.join(libraries, name));
    writeFileSync(path.join(directory, name), data);
    if (name === 'libplayer.so') { sha256 = createHash('sha256').update(data).digest('hex'); }
  }
  const player = path.join(directory, 'libplayer.so');
  const readelf = path.join(sdk, 'native/llvm/bin', process.platform === 'win32' ? 'llvm-readelf.exe' : 'llvm-readelf');
  const result = await runVerification(readelf, ['-n', player], {
    cwd: root, label: 'player-build-id', logDirectory: directory, timeoutMs: toolTimeoutMs,
  });
  const buildId = readFileSync(result.logPath, 'utf8').match(/Build ID:\s*([a-f0-9]+)/i)?.[1];
  return { sha256, buildId: buildId ?? null };
}

export async function verifyDeviceMedia({ root, sdk, output, mediaDir, filename, target }) {
  const fixtures = selectFixtures(mediaDir, filename);
  const directories = path.join(output, 'device-media');
  mkdirSync(directories, { recursive: true });
  const directory = mkdtempSync(path.join(directories, 'run-'));
  const libraries = path.join(root, 'entry/build/default/intermediates/stripped_native_libs/default/arm64-v8a');
  const hdcPath = path.join(sdk, 'toolchains', process.platform === 'win32' ? 'hdc.exe' : 'hdc');
  const hdc = async (args, label, timeoutMs = toolTimeoutMs, quiet = false) => {
    const result = await runVerification(hdcPath, [...(target ? ['-t', target] : []), ...args],
      { cwd: root, label, logDirectory: directory, timeoutMs, quiet });
    return result.logPath;
  };
  const modelLog = await hdc(['shell', 'param', 'get', 'const.product.model'], 'device-model');
  const sdkLog = await hdc(['shell', 'param', 'get', 'const.ohos.apiversion'], 'device-api');
  const architectureLog = await hdc(['shell', 'uname', '-m'], 'device-architecture');
  if (!/^aarch64\s*$/m.test(readFileSync(architectureLog, 'utf8'))) {
    throw new Error('The media probe requires an arm64 device');
  }
  const playerBuild = await stagePlayerLibraries(root, sdk, libraries, directory);
  const executable = await buildProbe(root, sdk, directory, directory);
  const remote = '/data/local/tmp/avcodec-media-' + randomUUID();
  const report = { modelLog: path.basename(modelLog), sdkLog: path.basename(sdkLog), playerBuild, cases: [] };
  const staged = [probeName, ...playerLibraryNames, ...fixtures.map(item => item.file)];
  await hdc(['shell', 'mkdir', remote], 'create-device-directory');
  try {
    await hdc(['file', 'send', executable, remote + '/' + probeName], 'send-probe');
    await hdc(['shell', 'chmod', '700', remote + '/' + probeName], 'make-probe-executable');
    for (const name of playerLibraryNames) {
      await hdc(['file', 'send', path.join(directory, name), remote + '/' + name], 'send-' + name);
    }
    for (const fixture of fixtures) {
      const localFile = path.join(mediaDir, fixture.file);
      await hdc(['file', 'send', localFile, remote + '/' + fixture.file], 'send-' + fixture.file);
      for (const mode of modes) {
        await runFixture(hdc, directory, remote, fixture, mode, report);
      }
      if (fixture.file === replayFixture) {
        await runFixture(hdc, directory, remote, fixture, modes[0], report, true);
      }
    }
  } finally {
    writeFileSync(path.join(directory, 'result.json'), JSON.stringify(report, null, 2) + '\n');
    await hdc(['shell', 'rm', '-f', ...staged.map(name => remote + '/' + name)], 'remove-device-fixtures');
    await hdc(['shell', 'rmdir', remote], 'remove-device-directory');
  }
  const failed = report.cases.filter(item => !item.pass);
  if (failed.length) { throw new Error(failed.length + ' media cases failed. Reports: ' + directory); }
  console.info(report.cases.length + ' media cases passed. Reports: ' + directory);
}
