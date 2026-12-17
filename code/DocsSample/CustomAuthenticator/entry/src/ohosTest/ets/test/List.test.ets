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

import abilityTest from './Ability.test';
import jsonPayloadTest from './JsonPayload.test';
import aadTest from './Aad.test';
import ipcTypesTest from './IpcTypes.test';
import ipcCodecTest from './IpcCodec.test';
import ukeySimulatorTest from './UKeySimulator.test';
import ukeyProviderTest from './UKeyProvider.test';
import keyStoreTest from './KeyStore.test';
import customAuthenticatorServiceTest from './CustomAuthenticatorService.test';

export default function testsuite() {
  abilityTest();
  jsonPayloadTest();
  aadTest();
  ipcTypesTest();
  ipcCodecTest();
  ukeySimulatorTest();
  ukeyProviderTest();
  keyStoreTest();
  customAuthenticatorServiceTest();
}
