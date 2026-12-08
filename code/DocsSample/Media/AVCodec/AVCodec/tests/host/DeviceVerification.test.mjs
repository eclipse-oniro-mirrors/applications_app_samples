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

import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, utimesSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseDeviceReport, verifyDeviceRun } from '../../scripts/DeviceVerification.mjs';
import { DEFAULT_DEVICE_CASES } from '../../scripts/DefaultDeviceCases.mjs';
import { runVerification } from '../../scripts/VerificationRunner.mjs';
import { matchUnsupported, parseMediaPlan, readMediaResult } from '../../scripts/DeviceMediaVerification.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const output = path.join(root, '.validation/device-runner-tests');
mkdirSync(output, { recursive: true });
const directory = mkdtempSync(path.join(output, 'run-'));
const reportPath = path.join(directory, 'test_result.txt');
const resultPath = path.join(directory, 'result.json');
const passing = 'class=Suite\ntest=Case\nresult=Success\n' +
  'Tests run: 1, Failure: 0, Error: 0, Pass: 1, Ignore: 0\n';

function testMediaPlan() {
  const expected = { outcome: 'completed', frames: 30, tailUs: 1200000, layouts: ['1920x1080', '1280x720'] };
  const runs = [{ scheduling: 'async', output: 'buffer', expected }];
  const fixture = { file: 'layout-switch.ts', runs };
  const plan = cases => JSON.stringify({ version: 1, cases });
  assert.deepEqual(parseMediaPlan(plan([fixture])), [fixture]);
  for (const item of [{ ...fixture, file: '../escape.ts' }, { ...fixture, file: 'file;exit.ts' },
    { ...fixture, runs: [...runs, ...runs] }, { ...fixture, runs: [{ ...runs[0], expected: { ...expected, frames: 0 } }] }]) {
    assert.throws(() => parseMediaPlan(plan([item])));
  }
  assert.throws(() => parseMediaPlan(plan([fixture, fixture])));
  const unsupported = { outcome: 'unsupported', stage: 'decoder.configure', code: 4 };
  const failure = stage => 'failure_stage=' + stage + ' failure_code=4\nMEDIA_FINISHED 1.000 exit=1\n';
  assert.ok(matchUnsupported(failure('decoder.configure'), unsupported));
  assert.ok(!matchUnsupported(failure('demuxer.create'), unsupported));
  assert.ok(!matchUnsupported(failure('decoder.configure').replace('exit=1', 'exit=124'), unsupported));
}
testMediaPlan();

function testReportValidation() {
  assert.equal(parseDeviceReport(passing, 1).pass, 1);
  assert.equal(parseDeviceReport(passing, 1, 'Suite#Case').cases.length, 1);
  for (const [source, count, scope] of [
    ['', 1], [passing, 0], [passing, 2], [passing, 1, 'Other'],
    [passing.replace('Failure: 0', 'Failure: 1'), 1],
    [passing.replace('Error: 0', 'Error: 1'), 1],
    [passing.replace('Ignore: 0', 'Ignore: 1'), 1],
    [passing.replace('result=Success', 'result=Fail'), 1],
    [passing.replace('test=Case\nresult=Success\n', ''), 1],
    [passing + passing, 1],
    [passing.replace('Tests run: 1', 'Tests run: 0'), 1]
  ]) {
    assert.throws(() => parseDeviceReport(source, count, scope));
  }
}

function testDefaultCaseIdentities() {
  const results = DEFAULT_DEVICE_CASES.map(id => {
    const [suite, name] = id.split('#');
    return `class=${suite}\ntest=${name}\nresult=Success\n`;
  });
  const count = results.length;
  const summary = `Tests run: ${count}, Failure: 0, Error: 0, Pass: ${count}, Ignore: 0\n`;
  const valid = results.join('') + summary;
  assert.equal(parseDeviceReport(valid, count, '', DEFAULT_DEVICE_CASES).pass, count);
  const [suite, name] = DEFAULT_DEVICE_CASES[0].split('#');
  const differentCase = 'ReplacementCase';
  const invalid = valid.replace(`test=${name}\n`, `test=${differentCase}\n`);
  assert.throws(() => parseDeviceReport(invalid, count, '', DEFAULT_DEVICE_CASES), error =>
    error.message.includes(`Missing: ${suite}#${name}`) &&
    error.message.includes(`Unexpected: ${suite}#${differentCase}`));
}

async function testFreshReportOwnership() {
  writeFileSync(reportPath, passing);
  const options = { reportPath, resultPath, expectedCount: 1 };
  const result = await verifyDeviceRun({ ...options, execute: async () => {
    assert.equal(existsSync(reportPath), false, 'The previous report is removed before execution');
    writeFileSync(reportPath, passing); return { logPath: 'run.log' };
  } });
  assert.equal(result.status, 'passed');
  assert.equal(JSON.parse(readFileSync(resultPath, 'utf8')).pass, 1);
  await assert.rejects(verifyDeviceRun({ ...options, execute: async () => ({}) }), /ENOENT/);
  assert.equal(JSON.parse(readFileSync(resultPath, 'utf8')).status, 'failed');
  await assert.rejects(verifyDeviceRun({ ...options, execute: async () => {
    writeFileSync(reportPath, passing); utimesSync(reportPath, 1, 1); return {};
  } }), /stale/);
  await assert.rejects(verifyDeviceRun({ ...options, execute: async () => {
    writeFileSync(reportPath, passing); throw new Error('device timed out');
  } }), /timed out/);
  const failed = JSON.parse(readFileSync(resultPath, 'utf8'));
  assert.equal(failed.status, 'failed');
  assert.equal(readFileSync(failed.reportPath, 'utf8'), passing);
}

async function testSuccessfulProcessWithFailedAssertions() {
  const command = 'require("node:fs").writeFileSync(process.argv[1], process.argv[2]);';
  await assert.rejects(verifyDeviceRun({ reportPath, resultPath, expectedCount: 1,
    execute: () => runVerification(process.execPath, ['-e', command, reportPath,
      passing.replace('Failure: 0', 'Failure: 1')],
    { cwd: root, logDirectory: directory, label: 'exit-zero-failure', timeoutMs: 5000, quiet: true })
  }), /assertions failed/);
  assert.equal(JSON.parse(readFileSync(resultPath, 'utf8')).status, 'failed');
}

async function testOverlappingRuns() {
  const options = { reportPath, resultPath, expectedCount: 1 };
  let finish;
  const waiting = new Promise(resolve => { finish = resolve; });
  const first = verifyDeviceRun({ ...options, execute: async runDirectory => {
    await waiting;
    assert.ok(existsSync(runDirectory));
    return {};
  } });
  let secondStarted = false;
  try {
    await assert.rejects(verifyDeviceRun({ ...options, execute: async () => {
      secondStarted = true;
      writeFileSync(reportPath, passing);
      return {};
    } }), /already owns the report/);
    assert.equal(secondStarted, false);
  } finally {
    finish();
    await assert.rejects(first, /ENOENT/);
  }
  const result = await verifyDeviceRun({ ...options, execute: async () => {
    writeFileSync(reportPath, passing);
    return {};
  } });
  assert.notEqual(result.reportPath, reportPath);
  assert.equal(readFileSync(result.reportPath, 'utf8'), passing);
}

function testOffscreenMediaResult() {
  const valid = 'MEDIA_RESULT round=1 complete=1 output=60 rendered=60 acquired=60 ' +
    'position_us=2360000 dropped=0 audio=12 software_fallback=0\r\n';
  const fixture = { frames: 60, tailUs: 2360000 };
  assert.equal(readMediaResult(valid, fixture).rendered, 60);
  for (const output of ['', valid + valid, valid.replace('complete=1', 'complete=0'),
    valid.replace('rendered=60', 'rendered=59'), valid.replace('acquired=60', 'acquired=0'),
    valid.replace('acquired=60', 'acquired=1'), valid.replace('acquired=60', 'acquired=61'),
    valid.replace('position_us=2360000', 'position_us=2359999')]) {
    assert.throws(() => readMediaResult(output, fixture));
  }
  const replay = valid.replace('round=1', 'round=2');
  assert.deepEqual(readMediaResult(valid + replay, fixture, true).rounds.map(row => row.audio), [12, 12]);
  for (const output of [valid, valid + valid, replay + valid, valid + replay.replace('audio=12', 'audio=0'),
    valid + replay.replace('dropped=0', 'dropped=1')]) {
    assert.throws(() => readMediaResult(output, fixture, true));
  }
}

testReportValidation();
testDefaultCaseIdentities();
testOffscreenMediaResult();
await testFreshReportOwnership();
await testSuccessfulProcessWithFailedAssertions();
await testOverlappingRuns();
console.info('Device verification: fresh reports, exact counts, case scope, failed assertions and timeout passed');
