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

// [Start rating_stars_faq]
// pages/RatingStarsFAQ.ets
@Entry
@Component
struct RatingStarsDemo {
  build() {
    Column({ space: 20 }) {
      // Recommended: set stars to 10 or fewer
      Text('Recommended (stars <= 10):')
      Rating()
        .stars(5)
        .stepSize(0.5)

      // Not recommended: setting too many stars may cause lag or crash
      Text('Not recommended (stars = 100):')
      Rating()
        .stars(100)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
// [End rating_stars_faq]
