/*
 * Copyright (c) 2026-2026 Huawei Device Co., Ltd.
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
 * @file MyMessageAble.ets
 * @brief 自定义Parcelable对象与常量定义
 *
 * 本文件定义了用于callee回调IPC数据序列化的MyMessageAble类，
 * 以及后台加载任务示例中使用的常量。
 */

import Logger from '../util/Logger'
import { rpc } from '@kit.IPCKit'

const TAG: string = 'MyMessageAble';

/**
 * MyMessageAble 自定义Parcelable对象
 * 用于在callee回调中进行IPC数据序列化与反序列化
 */
export class MyMessageAble implements rpc.Parcelable {

  constructor() {}

  marshalling(messageSequence: rpc.MessageSequence) {
    return true;
  }

  unmarshalling(messageSequence: rpc.MessageSequence) {
    return true;
  }
}
