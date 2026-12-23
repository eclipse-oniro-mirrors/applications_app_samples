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

class VideoPlayerMock {
  play(_fd: number, _size: number, _synchronous: boolean, _renderDirectly: boolean,
    _surfaceId: string): Promise<boolean> {
    return Promise.resolve(true);
  }

  stop(): void {}
}

const nativeMock: VideoPlayerMock = new VideoPlayerMock();

export default nativeMock;
