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

// [Start EnvFontScaleInitialization]
import { WithEnv } from '@kit.ArkUI';

@Entry
@ComponentV2
struct Index {
  build() {
    WithEnv() {
      FontScaleExample()
    }
    .env(WritableEnvKey.FONT_SCALE, 1.5)
  }
}

@ComponentV2
struct FontScaleExample {
  @Env(WritableEnvKey.FONT_SCALE) fontScale: number;
  // 构造阶段尚未取得局部字体缩放比例，此时读取结果为 undefined
  private fontScaleAtConstruction: number | undefined = this.readFontScale();

  private readFontScale(): number | undefined {
    return this.fontScale;
  }

  build() {
    Column() {
      Text(`构造阶段保存的字体缩放比例：${this.fontScaleAtConstruction}`)
      Text(`当前局部字体缩放比例：${this.fontScale}`)
    }
  }
}
// [End EnvFontScaleInitialization]
