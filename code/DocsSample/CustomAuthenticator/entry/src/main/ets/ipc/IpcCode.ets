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

/**
 * SA (HAP stub) <-> CA (CustomAuthenticator) IPC command codes.
 * Match the system-side IPC codes.
 *
 * Note: 50000 was renamed from the legacy getAuthenticatorParam to initAuthenticator.
 */
export enum IpcCode {
  COMMAND_INIT_AUTHENTICATOR = 50000,
  COMMAND_BEGIN_ENROLL = 50001,
  COMMAND_END_ENROLL = 50002,
  COMMAND_BEGIN_AUTHENTICATE = 50003,
  COMMAND_SUBMIT_PASSCODE = 50004,
  COMMAND_REMOVE = 50005,
  COMMAND_CANCEL = 50006,
  // Callback commands (HAP → SA)
  COMMAND_ON_ENROLL_RESULT = 50010,
  COMMAND_ON_AUTH_RESULT = 50011,
  COMMAND_ON_PROMPT = 50012,
  COMMAND_ON_AUTH_TIP = 50013,
}

export const INTERFACE_DESCRIPTOR = 'OHOS.UserIam.CustomAuth.ICustomAuthenticatorV1.ICustomAuthenticator';

export const AUTH_CALLBACK_DESCRIPTOR = 'OHOS.UserIam.CustomAuth.ICustomAuthenticatorV1.ICustomAuthCallback';
