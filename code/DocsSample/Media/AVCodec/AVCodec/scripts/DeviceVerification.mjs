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

import { closeSync, mkdirSync, mkdtempSync, openSync, readFileSync, renameSync, rmSync, statSync,
  writeFileSync } from 'node:fs';
import path from 'node:path';

function readCases(source) {
  const cases = [];
  let suite = '', name = '';
  for (const line of source.split(/\r?\n/)) {
    if (line.startsWith('class=')) { suite = line.slice(6).trim(); }
    if (line.startsWith('test=')) {
      if (name) { throw new Error('Device case has no result: ' + name); }
      name = line.slice(5).trim();
    }
    if (!line.startsWith('result=')) { continue; }
    if (!suite || !name) { throw new Error('Device result has no suite or case'); }
    cases.push({ suite, name, result: line.slice(7).trim() });
    name = '';
  }
  if (name) { throw new Error('Device case has no result: ' + name); }
  return cases;
}

function checkExpectedCases(actual, expected) {
  if (!expected) {
    return;
  }
  const expectedIds = new Set(expected);
  const missing = [...expectedIds].filter(id => !actual.has(id));
  const unexpected = [...actual].filter(id => !expectedIds.has(id));
  if (missing.length || unexpected.length) {
    throw new Error(`Device case identities differ. Missing: ${missing.join(', ') || 'none'}. ` +
      `Unexpected: ${unexpected.join(', ') || 'none'}.`);
  }
}

function archiveDeviceReport(reportPath, archive, started) {
  const metadata = statSync(reportPath);
  if (!metadata.isFile() || metadata.size === 0 || metadata.mtimeMs < started) {
    throw new Error('Device report is empty or stale: ' + reportPath);
  }
  const report = readFileSync(reportPath, 'utf8');
  writeFileSync(archive, report);
  return report;
}

export function parseDeviceReport(source, expectedCount, scope = '', expectedCases) {
  if (!Number.isSafeInteger(expectedCount) || expectedCount <= 0) {
    throw new Error('Expected device case count must be a positive integer');
  }
  const pattern = /Tests run:\s*(\d+),\s*Failure:\s*(\d+),\s*Error:\s*(\d+),\s*Pass:\s*(\d+),\s*Ignore:\s*(\d+)/g;
  const summaries = [...source.matchAll(pattern)];
  if (summaries.length !== 1) { throw new Error('Device report must contain one complete summary'); }
  const [run, failure, error, pass, ignore] = summaries[0].slice(1).map(Number);
  if (run !== pass || failure !== 0 || error !== 0 || ignore !== 0) {
    throw new Error(`Device assertions failed or incomplete: run=${run}, pass=${pass}, ` +
      `failure=${failure}, error=${error}, ignore=${ignore}, expected=${expectedCount}`);
  }
  const cases = readCases(source);
  const ids = new Set(cases.map(item => item.suite + '#' + item.name));
  if (cases.length !== run || ids.size !== run || cases.some(item => item.result !== 'Success')) {
    throw new Error('Device case results do not match the passing summary');
  }
  checkExpectedCases(ids, expectedCases);
  if (run !== expectedCount) {
    throw new Error(`Device case count differs. Expected ${expectedCount}, received ${run}.`);
  }
  const selections = scope ? scope.split(',') : [];
  if (selections.some(selection => !cases.some(item => selection === item.suite ||
    selection === item.suite + '#' + item.name)) || (selections.length && cases.some(item =>
    !selections.includes(item.suite) && !selections.includes(item.suite + '#' + item.name)))) {
    throw new Error('Device case selection does not match the requested scope');
  }
  return { run, failure, error, pass, ignore, suites: [...new Set(cases.map(item => item.suite))], cases };
}

// 删除旧报告后执行本次任务；进程成功仍须逐项校验断言和报告归属。
export async function verifyDeviceRun(options) {
  const { resultPath } = options;
  const lockPath = resultPath + '.lock';
  mkdirSync(path.dirname(resultPath), { recursive: true });
  let lock;
  try {
    lock = openSync(lockPath, 'wx');
  } catch (error) {
    if (error.code === 'EEXIST') {
      throw new Error('Device verification already owns the report: ' + lockPath, { cause: error });
    }
    throw error;
  }
  try {
    writeFileSync(lock, String(process.pid) + '\n');
    return await runWithReport(options);
  } finally {
    closeSync(lock);
    rmSync(lockPath);
  }
}

async function runWithReport({ reportPath, resultPath, expectedCount, scope = '', expectedCases, execute }) {
  const started = Date.now();
  const resultDirectory = path.dirname(resultPath);
  mkdirSync(resultDirectory, { recursive: true });
  const runDirectory = mkdtempSync(path.join(resultDirectory, 'device-run-'));
  const archive = path.join(runDirectory, path.basename(reportPath));
  const result = { status: 'running', reportPath: archive, expectedCount, scope };
  const writeResult = () => {
    const data = JSON.stringify(result, null, 2) + '\n';
    writeFileSync(path.join(runDirectory, 'device-result.json'), data);
    const temporary = path.join(runDirectory, 'latest-result.tmp');
    writeFileSync(temporary, data);
    renameSync(temporary, resultPath);
  };
  writeResult();
  try {
    rmSync(reportPath, { force: true });
    try {
      const execution = await execute(runDirectory);
      result.logPath = execution.logPath;
    } catch (error) {
      try {
        archiveDeviceReport(reportPath, archive, started);
      } catch (archiveError) {
        result.archiveError = archiveError.message;
      }
      throw error;
    }
    const report = archiveDeviceReport(reportPath, archive, started);
    Object.assign(result, parseDeviceReport(report, expectedCount, scope, expectedCases),
      { status: 'passed' });
    return result;
  } catch (error) {
    result.status = 'failed';
    result.message = error.message;
    throw error;
  } finally {
    writeResult();
  }
}
