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
import { IpcCode, INTERFACE_DESCRIPTOR } from './IpcCode';
import {
  writeInitOutput,
  readStringArray,
  readTemplateId,
  readByteArray,
  readBeginEnrollInput,
  readEndEnrollInput,
  writeEndEnrollOutput,
  readBeginAuthenticateInput,
} from './Codec';
import { callOnEnrollResult, callOnPrompt, callOnAuthResult } from './AuthCallbackProxy';
import { CustomAuthenticatorService } from '../service/CustomAuthenticatorService';
import type { EnrollCallbackResult, AuthCallbackResult, PromptInfo } from './Types';
import { ResultCode } from './Types';

const TAG = '[Sample_CustomAuthenticator]';
const DOMAIN = 0xF811;

export class CustomAuthStub extends rpc.RemoteObject {
  private service: CustomAuthenticatorService;
  private authCallbacks: Map<number, rpc.IRemoteObject> = new Map();

  constructor() {
    super(INTERFACE_DESCRIPTOR);
    this.service = new CustomAuthenticatorService();
  }

  /**
   * Lifecycle teardown: zero and drop all in-flight sessions so a pending Model B session does not leak its
   * sessionKey/sharedKey/authenticatorSecret when the peer disconnects or the extension is destroyed without
   * submitPasscode/cancel. Called by the ExtensionAbility onDisconnect/onDestroy.
   */
  dispose(): void {
    this.service.cleanupAllSessions();
    this.authCallbacks.clear();
  }

  onRemoteMessageRequest(code: number, data: rpc.MessageSequence, reply: rpc.MessageSequence,
    options: rpc.MessageOption): boolean | Promise<boolean> {
    try {
      const descriptor = data.readInterfaceToken();
      if (descriptor !== INTERFACE_DESCRIPTOR) {
        hilog.error(DOMAIN, TAG, `descriptor mismatch: ${descriptor}`);
        return false;
      }
    } catch (e) {
      hilog.error(DOMAIN, TAG, `readInterfaceToken exception: ${e}`);
      return false;
    }

    switch (code) {
      case IpcCode.COMMAND_INIT_AUTHENTICATOR:
        return this.handleInitAuthenticator(data, reply);
      case IpcCode.COMMAND_BEGIN_ENROLL:
        return this.handleBeginEnroll(data, reply);
      case IpcCode.COMMAND_END_ENROLL:
        return this.handleEndEnroll(data, reply);
      case IpcCode.COMMAND_BEGIN_AUTHENTICATE:
        return this.handleBeginAuthenticate(data, reply);
      case IpcCode.COMMAND_SUBMIT_PASSCODE:
        return this.handleSubmitPasscode(data, reply);
      case IpcCode.COMMAND_REMOVE:
        return this.handleRemove(data, reply);
      case IpcCode.COMMAND_CANCEL:
        return this.handleCancel(data, reply);
      default:
        hilog.warn(DOMAIN, TAG, `unknown code: ${code}`);
        return false;
    }
  }

  // initAuthenticator([in] templateIds[], [out] InitOutput).
  private handleInitAuthenticator(data: rpc.MessageSequence, reply: rpc.MessageSequence): boolean {
    try {
      const templateIds = readStringArray(data);
      const result = this.service.initAuthenticator(templateIds);
      reply.writeInt(result.resultCode);
      writeInitOutput(reply, result.initOutput);
      hilog.info(DOMAIN, TAG,
        `handleInitAuthenticator done: resultCode=${result.resultCode}, ` +
        `held=${result.initOutput.authenticatorTemplateIds.length}`);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, `handleInitAuthenticator exception: ${e}`);
      return false;
    }
  }

  private async handleBeginEnroll(data: rpc.MessageSequence, reply: rpc.MessageSequence): Promise<boolean> {
    try {
      const input = readBeginEnrollInput(data);
      const callback = data.readRemoteObject();
      hilog.info(DOMAIN, TAG, `handleBeginEnroll: requestId=${input.requestId}, hasCallback=${callback !== null}`);

      const result: EnrollCallbackResult = await this.service.beginEnrollSync(input);

      reply.writeInt(result.resultCode);

      if (result.resultCode === ResultCode.SUCCESS && callback !== null) {
        callOnEnrollResult(callback, result);
      }

      hilog.info(DOMAIN, TAG, `handleBeginEnroll done: resultCode=${result.resultCode}`);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, `handleBeginEnroll exception: ${e}`);
      return false;
    }
  }

  private async handleEndEnroll(data: rpc.MessageSequence, reply: rpc.MessageSequence): Promise<boolean> {
    try {
      const input = readEndEnrollInput(data);
      const output = await this.service.endEnroll(input);
      writeEndEnrollOutput(reply, output);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, `handleEndEnroll exception: ${e}`);
      return false;
    }
  }

  private async handleBeginAuthenticate(data: rpc.MessageSequence,
    reply: rpc.MessageSequence): Promise<boolean> {
    try {
      const input = readBeginAuthenticateInput(data);
      const callback = data.readRemoteObject();
      hilog.info(DOMAIN, TAG,
        `handleBeginAuthenticate: requestId=${input.requestId}, userId=${input.userId}, ` +
        `hasCallback=${callback !== null}`);

      const result = await this.service.beginAuthenticateSync(input);

      reply.writeInt(result.resultCode);

      if (callback !== null) {
        if (result.completed) {
          // Inline completion (Model A, no onPrompt sent): beginAuthenticate has already
          // produced an auth result (success or failure); immediately reply via onAuthResult.
          const authResult: AuthCallbackResult = {
            resultCode: result.resultCode,
            templateId: result.templateId,
            encryptedData: result.encryptedData,
          };
          callOnAuthResult(callback, authResult);
        } else if (result.resultCode === ResultCode.SUCCESS) {
          // Prompt mode (Model B): send onPrompt only on success, then complete via
          // submitPasscode; on failure, rely on the reply resultCode (no callback sent).
          this.authCallbacks.set(input.requestId, callback);
          const prompt: PromptInfo = { templateId: result.templateId, encryptedData: result.encryptedData };
          callOnPrompt(callback, prompt);
        }
      }

      hilog.info(DOMAIN, TAG,
        `handleBeginAuthenticate done: resultCode=${result.resultCode}, ` +
        `templateId=${result.templateId}, completed=${result.completed ?? false}`);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, `handleBeginAuthenticate exception: ${e}`);
      return false;
    }
  }

  private async handleSubmitPasscode(data: rpc.MessageSequence,
    reply: rpc.MessageSequence): Promise<boolean> {
    try {
      const requestId = data.readInt();
      // CS writes passcodeCipherText via WriteByteVectorAsInt32 = int32(count) + N x int32(byte).
      // When count=0 it only writes int32(0) with no payload. readByteArray first does readInt
      // to get count, then loops; for count=0 it loops 0 times and triggers no NAPI array
      // assertions, so we read count first and short-circuit.
      const passcodeCount = data.readInt();
      const passcodeCipherText: number[] = passcodeCount === 0 ? [] : readByteArray(data, passcodeCount);
      hilog.info(DOMAIN, TAG, `handleSubmitPasscode: requestId=${requestId}, passcodeLen=${passcodeCipherText.length}`);

      const result: AuthCallbackResult = await this.service.submitPasscodeSync(requestId, passcodeCipherText);

      reply.writeInt(result.resultCode);

      const cb = this.authCallbacks.get(requestId);
      if (cb !== undefined) {
        callOnAuthResult(cb, result);
        this.authCallbacks.delete(requestId);
      }

      hilog.info(DOMAIN, TAG,
        `handleSubmitPasscode done: resultCode=${result.resultCode}, templateId=${result.templateId}`);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, `handleSubmitPasscode exception: ${e}`);
      return false;
    }
  }

  // remove([in] templateId, [out] resultCode).
  private async handleRemove(data: rpc.MessageSequence, reply: rpc.MessageSequence): Promise<boolean> {
    try {
      const templateId = readTemplateId(data);
      const resultCode = await this.service.remove(templateId);
      reply.writeInt(resultCode);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, `handleRemove exception: ${e}`);
      return false;
    }
  }

  private async handleCancel(data: rpc.MessageSequence, reply: rpc.MessageSequence): Promise<boolean> {
    try {
      const requestId = data.readInt();
      const resultCode = await this.service.cancel(requestId);
      this.authCallbacks.delete(requestId);
      reply.writeInt(resultCode);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, `handleCancel exception: ${e}`);
      return false;
    }
  }
}
