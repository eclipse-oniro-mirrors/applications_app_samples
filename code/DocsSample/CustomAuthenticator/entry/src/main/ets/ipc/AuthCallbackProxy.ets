/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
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

import { rpc } from '@kit.IPCKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import type { EnrollCallbackResult, PromptInfo, AuthCallbackResult } from './Types';
import { writeByteVectorAsInt32, writeEncryptedData, writeTemplateId } from './Codec';
import { IpcCode, AUTH_CALLBACK_DESCRIPTOR } from './IpcCode';

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;

async function sendOneway(proxy: rpc.IRemoteObject, cmd: number,
  writer: (data: rpc.MessageSequence) => void): Promise<void> {
  const data = rpc.MessageSequence.create();
  const reply = rpc.MessageSequence.create();
  const option = new rpc.MessageOption(rpc.MessageOption.TF_ASYNC);
  try {
    data.writeInterfaceToken(AUTH_CALLBACK_DESCRIPTOR);
    writer(data);
    await proxy.sendMessageRequest(cmd, data, reply, option);
  } catch (e) {
    // If callback IPC failures are silently swallowed, the SA side waits the full 1-minute
    // timeout before cleaning up. Log an ERROR here to help diagnose the dangling case where
    // the SA times out but the CA believes the callback was delivered.
    hilog.error(DOMAIN, TAG, `sendOneway callback failed: cmd=${cmd}, err=${e}`);
  } finally {
    data.reclaim();
    reply.reclaim();
  }
}

export async function callOnEnrollResult(proxy: rpc.IRemoteObject, result: EnrollCallbackResult): Promise<void> {
  await sendOneway(proxy, IpcCode.COMMAND_ON_ENROLL_RESULT, (data) => {
    data.writeInt(result.resultCode);
    writeByteVectorAsInt32(data, result.challenge);
    writeByteVectorAsInt32(data, result.publicKey);
  });
}

// onAuthResult: resultCode -> templateId (plaintext outer) -> encryptedData.
export async function callOnAuthResult(proxy: rpc.IRemoteObject, result: AuthCallbackResult): Promise<void> {
  await sendOneway(proxy, IpcCode.COMMAND_ON_AUTH_RESULT, (data) => {
    data.writeInt(result.resultCode);
    writeTemplateId(data, result.templateId);
    writeEncryptedData(data, result.encryptedData);
  });
}

// onPrompt: templateId (plaintext outer) -> encryptedData.
export async function callOnPrompt(proxy: rpc.IRemoteObject, prompt: PromptInfo): Promise<void> {
  await sendOneway(proxy, IpcCode.COMMAND_ON_PROMPT, (data) => {
    writeTemplateId(data, prompt.templateId);
    writeEncryptedData(data, prompt.encryptedData);
  });
}
