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

// [Start cmake_hello_cpp]
#include <iostream>
#include "sum.h"

int main(int, const char **)
{
    std::cout << "hello world!" << std::endl;
    int total = Sum(1, 100);
    std::cout << "Sum 1 + 100=" << total << std::endl;
    return 0;
}
// [End cmake_hello_cpp]
