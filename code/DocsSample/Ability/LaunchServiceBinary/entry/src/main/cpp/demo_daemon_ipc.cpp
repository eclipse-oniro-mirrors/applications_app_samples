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

#include <atomic>
#include <cstring>
#include <new>
#include <unistd.h>

#include <AbilityKit/ability_runtime/launch_service.h>
#include <IPCKit/ipc_cremote_object.h>
#include <IPCKit/ipc_error_code.h>

#include "hilog/log.h"

#undef LOG_DOMAIN
#define LOG_DOMAIN 0x0201

#undef LOG_TAG
#define LOG_TAG "DemoDaemonIpc"

namespace {
constexpr uint32_t COMMAND_ADD = 1001;
constexpr int32_t MAX_IPC_MEM_SIZE = 128;
constexpr const char *DESCRIPTOR = "com.samples.launchserviceservice.DemoDaemonIpc";
std::atomic<bool> g_running { true };
OHIPCRemoteStub *g_stub = nullptr;

void *IpcMemAlloc(int32_t len)
{
    if (len > MAX_IPC_MEM_SIZE) {
        return nullptr;
    }
    return new (std::nothrow) char[len];
}

void ReleaseIpcMem(void *ipcMem)
{
    delete[] reinterpret_cast<char *>(ipcMem);
}

bool CheckInterfaceToken(const OHIPCParcel *data)
{
    char *token = nullptr;
    int32_t tokenLen = 0;
    int ret = OH_IPCParcel_ReadInterfaceToken(data, &token, &tokenLen, IpcMemAlloc);
    if (ret != OH_IPC_SUCCESS) {
        return false;
    }
    bool tokenCheckRes = strcmp(token, DESCRIPTOR) == 0;
    ReleaseIpcMem(token);
    return tokenCheckRes;
}

// [Start launch_service_ipc_stub]
int OnRemoteRequest(uint32_t code, const OHIPCParcel *data, OHIPCParcel *reply, void *userData)
{
    if (data == nullptr || reply == nullptr) {
        return OH_IPC_CHECK_PARAM_ERROR;
    }
    if (!CheckInterfaceToken(data)) {
        return OH_IPC_CHECK_PARAM_ERROR;
    }
    if (code != COMMAND_ADD) {
        return OH_IPC_CHECK_PARAM_ERROR;
    }
    int32_t a = 0;
    int32_t b = 0;
    if (OH_IPCParcel_ReadInt32(data, &a) != OH_IPC_SUCCESS || OH_IPCParcel_ReadInt32(data, &b) != OH_IPC_SUCCESS) {
        return OH_IPC_PARCEL_READ_ERROR;
    }
    int32_t result = a + b;
    if (OH_IPCParcel_WriteInt32(reply, result) != OH_IPC_SUCCESS) {
        return OH_IPC_PARCEL_WRITE_ERROR;
    }
    return OH_IPC_SUCCESS;
}
// [End launch_service_ipc_stub]

// [Start launch_service_ipc_on_connect]
OHIPCRemoteStub *OnConnect(OH_AbilityRuntime_LaunchServiceHandle service)
{
    OH_LOG_INFO(LOG_APP, "DemoDaemonIpc OnConnect");
    return g_stub;
}

void OnDisconnect(OH_AbilityRuntime_LaunchServiceHandle service)
{
    OH_LOG_INFO(LOG_APP, "DemoDaemonIpc OnDisconnect");
}
// [End launch_service_ipc_on_connect]
}

// [Start launch_service_ipc_publish]
int main()
{
    OH_LOG_INFO(LOG_APP, "DemoDaemonIpc started");
    g_stub = OH_IPCRemoteStub_Create(DESCRIPTOR, OnRemoteRequest, nullptr, nullptr);
    if (g_stub == nullptr) {
        OH_LOG_ERROR(LOG_APP, "DemoDaemonIpc create stub failed");
        return 1;
    }
    OH_AbilityRuntime_LaunchServiceHandle service = OH_AbilityRuntime_LaunchService_Create();
    if (service == nullptr) {
        OH_LOG_ERROR(LOG_APP, "DemoDaemonIpc create launch service failed");
        return 1;
    }
    AbilityRuntime_ErrorCode err = OH_AbilityRuntime_LaunchService_RegisterOnConnectFunc(service, OnConnect);
    if (err != ABILITY_RUNTIME_ERROR_CODE_NO_ERROR) {
        OH_LOG_ERROR(LOG_APP, "DemoDaemonIpc register onConnect func failed: %{public}d", err);
        return 1;
    }
    err = OH_AbilityRuntime_LaunchService_RegisterOnDisconnectFunc(service, OnDisconnect);
    if (err != ABILITY_RUNTIME_ERROR_CODE_NO_ERROR) {
        OH_LOG_ERROR(LOG_APP, "DemoDaemonIpc register onDisconnect func failed: %{public}d", err);
        return 1;
    }
    err = OH_AbilityRuntime_LaunchService_Publish(service);
    if (err != ABILITY_RUNTIME_ERROR_CODE_NO_ERROR) {
        OH_LOG_ERROR(LOG_APP, "DemoDaemonIpc publish failed: %{public}d", err);
        return 1;
    }
    // [StartExclude launch_service_ipc_publish]
    // 业务逻辑
    while (g_running) {
        sleep(1);
    }
    OH_IPCRemoteStub_Destroy(g_stub);
    // [EndExclude launch_service_ipc_publish]
    return 0;
}
// [End launch_service_ipc_publish]
