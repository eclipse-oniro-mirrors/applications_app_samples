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

import { CompletedRoutableCard } from '../../common/Card';
import resource from '../../common/Resource';
import { Route } from '../../common/Route';
import { RecoverableStoragePlainObjectDecorator } from './RecoverableStoragePlainObject';
import { RecoverableStorageObservedObjectDecorator } from './RecoverableStorageObservedObject';
import { RecoverableStorageObservedV2ObjectDecorator } from './RecoverableStorageObservedV2Object';
import { RecoverableStorageContainerDecorator } from './RecoverableStorageContainer';
import { RecoverableStorageNotifyOnErrorDecorator } from './RecoverableStorageNotifyOnError';

export const RECOVERABLE_STORAGE: string = 'recoverable_storage';

const routes: Route[] = [
  {
    name: `${RECOVERABLE_STORAGE}/RecoverableStorage_PlainObject`,
    title: resource.resourceToString($r('app.string.recoverable_storage_plain_object')),
    description: $r('app.string.recoverable_storage_plain_object_desc')
  },
  {
    name: `${RECOVERABLE_STORAGE}/RecoverableStorage_ObservedObject`,
    title: resource.resourceToString($r('app.string.recoverable_storage_observed_object')),
    description: $r('app.string.recoverable_storage_observed_object_desc')
  },
  {
    name: `${RECOVERABLE_STORAGE}/RecoverableStorage_ObservedV2Object`,
    title: resource.resourceToString($r('app.string.recoverable_storage_observed_v2_object')),
    description: $r('app.string.recoverable_storage_observed_v2_object_desc')
  },
  {
    name: `${RECOVERABLE_STORAGE}/RecoverableStorage_Container`,
    title: resource.resourceToString($r('app.string.recoverable_storage_container')),
    description: $r('app.string.recoverable_storage_container_desc')
  },
  {
    name: `${RECOVERABLE_STORAGE}/RecoverableStorage_NotifyOnError`,
    title: resource.resourceToString($r('app.string.recoverable_storage_notify_on_error')),
    description: $r('app.string.recoverable_storage_notify_on_error_desc')
  },
];

@Builder
export function recoverableStorageDestination(name: string) {
  if (name === RECOVERABLE_STORAGE) {
    RecoverableStorageExample();
  } else if (name === `${RECOVERABLE_STORAGE}/RecoverableStorage_PlainObject`) {
    RecoverableStoragePlainObjectDecorator();
  } else if (name === `${RECOVERABLE_STORAGE}/RecoverableStorage_ObservedObject`) {
    RecoverableStorageObservedObjectDecorator();
  } else if (name === `${RECOVERABLE_STORAGE}/RecoverableStorage_ObservedV2Object`) {
    RecoverableStorageObservedV2ObjectDecorator();
  } else if (name === `${RECOVERABLE_STORAGE}/RecoverableStorage_Container`) {
    RecoverableStorageContainerDecorator();
  } else if (name === `${RECOVERABLE_STORAGE}/RecoverableStorage_NotifyOnError`) {
    RecoverableStorageNotifyOnErrorDecorator();
  }
}

@Entry
@Component
struct RecoverableStorageExample {
  @Consume pathStack: NavPathStack;

  build() {
    NavDestination() {
      List({ space: 12 }) {
        ForEach(routes, (route: Route) => {
          ListItem() {
            CompletedRoutableCard({ title: route.title, description: route.description })
          }
          .width('100%')
          .onClick(() => {
            this.pathStack.pushPath({ name: route.name });
          })
        })
      }
      .width('100%')
      .height('100%')
      .contentStartOffset(56)
      .padding({ left: 16, right: 16 })
    }
    .backgroundColor($r('sys.color.comp_background_focus'))
    .title($r('app.string.recoverable_storage'), {
      backgroundBlurStyle: BlurStyle.COMPONENT_THICK,
      barStyle: BarStyle.STACK
    })
  }
}
