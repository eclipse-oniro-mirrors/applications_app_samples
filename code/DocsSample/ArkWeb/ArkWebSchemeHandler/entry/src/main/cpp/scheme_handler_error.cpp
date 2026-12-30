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

#include "scheme_handler_error.h"

#include <new>
#include <string>

#include "hilog/log.h"
#include "web/arkweb_net_error_list.h"
#include "web/arkweb_scheme_handler.h"

#undef LOG_TAG
#define LOG_TAG "ss-handler-error"

namespace {

ArkWeb_SchemeHandler *g_errorSchemeHandler = nullptr;

// 业务自定义错误码：Web内核不解析，仅在请求以网络错误结束时通过onErrorReceive透传给应用。
constexpr int32_t BUSINESS_ERROR_TOKEN_EXPIRED = 1001;
constexpr int32_t BUSINESS_ERROR_ACCESS_DENIED = 1002;
constexpr int32_t HTTP_STATUS_UNAUTHORIZED = 401;

// 模拟不同业务请求路径，分别演示连接失败、响应头携带业务错误码、直接携带业务错误码失败三种场景。
constexpr const char *PATH_OFFLINE = "/offline";
constexpr const char *PATH_AUTH_EXPIRED = "/auth-expired";
constexpr const char *PATH_BLOCKED = "/blocked";

struct ErrorInfoUserData {
    ArkWeb_ErrorInfo *errorInfo = nullptr;
};

void OnErrorRequestStop(const ArkWeb_SchemeHandler *schemeHandler,
                        const ArkWeb_ResourceRequest *request)
{
    if (!request) {
        OH_LOG_ERROR(LOG_APP, "on error request stop request is nullptr.");
        return;
    }

    auto *userData = static_cast<ErrorInfoUserData *>(OH_ArkWebResourceRequest_GetUserData(request));
    if (userData) {
        if (userData->errorInfo) {
            OH_ArkWeb_DestroyErrorInfo(userData->errorInfo);
            userData->errorInfo = nullptr;
        }
        delete userData;
    }
}

void HandleBlockedRequest(const ArkWeb_ResourceHandler *resourceHandler)
{
    // 场景3：请求被本地风控拦截、无服务端响应时，直接通过ArkWeb_ErrorInfo携带业务错误码结束请求。
    // [Start did_fail_with_error_info_cpp]
    // 创建一个ArkWeb_ErrorInfo对象。
    ArkWeb_ErrorInfo *errorInfo = nullptr;
    OH_ArkWeb_CreateErrorInfo(&errorInfo);
    // [StartExclude did_fail_with_error_info_cpp]
    if (!errorInfo) {
        OH_LOG_ERROR(LOG_APP, "create error info failed.");
        return;
    }
    // [EndExclude did_fail_with_error_info_cpp]

    // 设置网络错误码，用于结束当前请求并触发onErrorReceive。
    OH_ArkWebErrorInfo_SetErrorCode(errorInfo, ARKWEB_ERR_FAILED);
    // 设置业务自定义错误码常量（示例中为1002，表示风控拦截），Web内核不解析该错误码，仅通过onErrorReceive事件透传给应用。
    OH_ArkWebErrorInfo_SetCustomErrorCode(errorInfo, BUSINESS_ERROR_ACCESS_DENIED);
    // 设置为true时，无需先调用OH_ArkWebResourceHandler_DidReceiveResponse。
    OH_ArkWebErrorInfo_SetCompleteIfNoResponse(errorInfo, true);

    // 结束当前请求并携带错误信息，Web内核触发onErrorReceive事件时将自定义错误码透传给应用。
    OH_ArkWebResourceHandler_DidFailWithErrorInfo(resourceHandler, errorInfo);

    // ArkWeb_ErrorInfo不再使用时需要销毁，避免内存泄漏。
    OH_ArkWeb_DestroyErrorInfo(errorInfo);
    // [End did_fail_with_error_info_cpp]
}

void HandleAuthExpiredRequest(ArkWeb_ResourceRequest *resourceRequest,
                              const ArkWeb_ResourceHandler *resourceHandler)
{
    // 场景2：服务端/网关返回登录态失效（401 + 业务错误码1001）时，将ArkWeb_ErrorInfo关联到Response。
    ArkWeb_ErrorInfo *errorInfo = nullptr;
    OH_ArkWeb_CreateErrorInfo(&errorInfo);
    if (!errorInfo) {
        OH_LOG_ERROR(LOG_APP, "create error info for response failed.");
        return;
    }
    OH_ArkWebErrorInfo_SetErrorCode(errorInfo, ARKWEB_ERR_FAILED);
    OH_ArkWebErrorInfo_SetCustomErrorCode(errorInfo, BUSINESS_ERROR_TOKEN_EXPIRED);

    // errorInfo所有权不会转移，保存在UserData中确保在ArkWeb_OnRequestStop触发前保持有效，并在Stop回调中销毁。
    auto *userData = new (std::nothrow) ErrorInfoUserData();
    if (!userData) {
        OH_ArkWeb_DestroyErrorInfo(errorInfo);
        OH_LOG_ERROR(LOG_APP, "allocate user data failed.");
        return;
    }
    userData->errorInfo = errorInfo;
    OH_ArkWebResourceRequest_SetUserData(resourceRequest, userData);

    // [Start response_set_error_info_cpp]
    // 创建一个ArkWeb_Response对象。
    ArkWeb_Response *response = nullptr;
    OH_ArkWeb_CreateResponse(&response);
    // [StartExclude response_set_error_info_cpp]
    if (!response) {
        OH_LOG_ERROR(LOG_APP, "create response failed.");
        return;
    }
    OH_ArkWebResponse_SetStatus(response, HTTP_STATUS_UNAUTHORIZED);
    OH_ArkWebResponse_SetCharset(response, "UTF-8");
    OH_ArkWebResponse_SetHeaderByName(response, "x-biz-error", "token-expired", false);
    // [EndExclude response_set_error_info_cpp]

    // 将携带网络错误码与自定义错误码的错误信息设置到Response。
    OH_ArkWebResponse_SetErrorInfo(response, errorInfo);

    // 将Response传递给Web内核。
    OH_ArkWebResourceHandler_DidReceiveResponse(resourceHandler, response);

    // 使用网络错误码结束当前请求。
    OH_ArkWebResourceHandler_DidFailWithError(resourceHandler, ARKWEB_ERR_FAILED);

    // ArkWeb_Response不再使用时需要销毁，避免内存泄漏。
    OH_ArkWeb_DestroyResponse(response);
    // [End response_set_error_info_cpp]
}

// [Start did_fail_with_error_v2_cpp]
void OnURLRequestStart(const ArkWeb_SchemeHandler *schemeHandler, ArkWeb_ResourceRequest *resourceRequest,
                       const ArkWeb_ResourceHandler *resourceHandler, bool *intercept)
{
    // [StartExclude did_fail_with_error_v2_cpp]
    char *url = nullptr;
    OH_ArkWebResourceRequest_GetUrl(resourceRequest, &url);
    if (!url) {
        *intercept = false;
        return;
    }

    std::string urlStr(url);
    OH_ArkWeb_ReleaseString(url);
    OH_LOG_INFO(LOG_APP, "intercept request url: %{public}s", urlStr.c_str());

    if (urlStr.find(PATH_AUTH_EXPIRED) != std::string::npos) {
        *intercept = true;
        HandleAuthExpiredRequest(resourceRequest, resourceHandler);
        return;
    }
    if (urlStr.find(PATH_BLOCKED) != std::string::npos) {
        *intercept = true;
        HandleBlockedRequest(resourceHandler);
        return;
    }
    if (urlStr.find(PATH_OFFLINE) == std::string::npos) {
        // 正常页面不拦截，交由Web内核加载。
        *intercept = false;
        return;
    }
    // [EndExclude did_fail_with_error_v2_cpp]
    *intercept = true;
    // 直接返回网络错误码ARKWEB_ERR_CONNECTION_FAILED结束该请求。
    OH_ArkWebResourceHandler_DidFailWithErrorV2(resourceHandler, ARKWEB_ERR_CONNECTION_FAILED, true);
}
// [End did_fail_with_error_v2_cpp]

} // namespace

napi_value SetErrorSchemeHandler(napi_env env, napi_callback_info info)
{
    (void)env;
    (void)info;

    if (g_errorSchemeHandler == nullptr) {
        OH_ArkWeb_CreateSchemeHandler(&g_errorSchemeHandler);
    }
    if (g_errorSchemeHandler == nullptr) {
        OH_LOG_ERROR(LOG_APP, "create error scheme handler failed.");
        return nullptr;
    }

    OH_ArkWebSchemeHandler_SetOnRequestStart(g_errorSchemeHandler, OnURLRequestStart);
    OH_ArkWebSchemeHandler_SetOnRequestStop(g_errorSchemeHandler, OnErrorRequestStop);
    OH_ArkWeb_SetSchemeHandler("https", "scheme-handler-error", g_errorSchemeHandler);
    return nullptr;
}
