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

#ifndef UIC_AGENT_H
#define UIC_AGENT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * UI信息采集和交互注入特性对外唯一接口（纯 C ABI）。
 *
 * 本特性不直接对接 NAPI：接口只出现 C 类型与不透明句柄
 * （NodeContent 句柄以 void* 传递），回调一律为 C 函数指针。
 * 宿主 NAPI 适配层负责 ArkTS 对象与句柄的转换以及回调桥接。
 *
 * 线程约定：除 CollectImages 可在任意线程提交（回调在目标 UI 实例的
 * UI 线程执行）外，其余接口必须在目标 UI 实例的 UI 线程调用；
 * 非 UI 线程调用返回 UICAGENT_E_WRONG_THREAD，安全拒绝。
 * Attach 须在 UI 线程调用，其调用线程被记录为该 UI 实例的 UI 线程基准。
 */

/* 统一错误码。任意调用顺序、任意线程组合下均以此返回，不崩溃、不阻塞。 */
typedef enum {
    UICAGENT_OK = 0,          /* 成功。 */
    UICAGENT_E_NOT_ATTACHED,  /* 尚未 Attach 或锚点不可用。 */
    UICAGENT_E_DETACHED,      /* 已 Detach，接口不可用。 */
    UICAGENT_E_BUSY,          /* 同类请求在途，拒绝重入（不排队不等待）。 */
    UICAGENT_E_WRONG_THREAD,  /* 非 UI 线程调用受限接口。 */
    UICAGENT_E_REENTRANT,     /* 特性回调内重入特性接口。 */
    UICAGENT_E_INVALID_ARG,   /* 参数非法。 */
    UICAGENT_E_TIMEOUT,       /* 自动演示步骤等待事件超时。 */
    UICAGENT_E_API_FAIL       /* 底层 C API 失败，原始错误码见日志与 detail。 */
} UICAGENT_ErrorCode;

/* 控件树采集选项。开关含义与底层 C 接口一一对应。 */
typedef struct UICAgent_TreeOptions {
    unsigned visibleOnly;        /* 全量树(false) / 可见树(true)。 */
    unsigned filterLayout;       /* 纯布局过滤。 */
    unsigned filterOccluded;     /* 遮挡过滤，仅可见树请求有效。 */
    float occlusionThreshold;    /* 遮挡判定不透明度阈值，取值[0.0, 1.0]，默认1.0。 */
    unsigned interaction;        /* 交互属性开关。 */
    unsigned accessibility;      /* 无障碍属性开关。 */
    unsigned visual;             /* 高级视觉属性开关。 */
    unsigned functional;         /* 高级功能属性开关。 */
} UICAgent_TreeOptions;

/* 采集结果回显的生效配置，用于体现开关与配置的差异性。 */
typedef struct UICAgent_TreeConfig {
    unsigned treeMode;           /* 0=FULL，1=VISIBLE。 */
    unsigned filterLayout;
    unsigned filterOccluded;
    float occlusionThreshold;
    unsigned interaction;
    unsigned accessibility;
    unsigned visual;
    unsigned functional;
} UICAgent_TreeConfig;

/* 单次采集结果直接得出的轻量统计（无差异对比统计）。 */
typedef struct UICAgent_TreeStats {
    unsigned totalNodes;         /* 本次结果节点总数。 */
    unsigned withInteraction;    /* 含交互信息字段的节点数。 */
    unsigned withAccessibility;  /* 含无障碍信息字段的节点数。 */
    unsigned withVisual;         /* 含高级视觉分区的节点数。 */
    unsigned withFunctional;     /* 含高级功能分区的节点数。 */
} UICAgent_TreeStats;

/* 控件树采集结果。json 为堆副本，由调用方经 UICAgent_FreeTreeResult 归还。 */
typedef struct UICAgent_TreeResult {
    UICAgent_TreeConfig config;  /* 生效配置回显。 */
    UICAgent_TreeStats stats;    /* 结果统计。 */
    char* json;                  /* 树 JSON 副本，由 UICAgent_FreeTreeResult 释放。 */
} UICAgent_TreeResult;

typedef void (*UICAgent_TreeCallback)(const UICAgent_TreeResult* result, void* userData);

/* 页面变化事件订阅选项。 */
typedef struct UICAgent_ChangeOptions {
    unsigned withStart;          /* 是否上报起始事件。 */
    unsigned watchPage;          /* 关注页面变化。 */
    unsigned watchScroll;        /* 关注滚动变化。 */
    unsigned watchOverlay;       /* 关注浮层变化。 */
    unsigned ignoreScrollBy;     /* 忽略 scrollBy 来源。 */
    unsigned ignoreScrollTo;     /* 忽略 scrollTo 来源。 */
    unsigned ignoreToast;        /* 忽略 Toast 来源。 */
} UICAgent_ChangeOptions;

/* 单条页面变化事件。json 为堆副本，回调返回后由特性释放；需要留存请自行拷贝。 */
typedef struct UICAgent_ChangeEvent {
    int type;                    /* 事件类型枚举值。 */
    long long timestamp;         /* 事件时间戳（纳秒）。 */
    long long durationNs;        /* 与同类型开始事件配对得出的周期时长，无配对时为0。 */
    char* json;                  /* 事件 JSON 副本。 */
    unsigned jsonSize;           /* JSON 字节数。 */
} UICAgent_ChangeEvent;

typedef void (*UICAgent_ChangeCallback)(const UICAgent_ChangeEvent* event, void* userData);

/* 节点图片采集结果项。pixelmap 为 OH_PixelmapNative 不透明指针（native 形态）。 */
typedef struct UICAgent_ImageItem {
    unsigned long long nodeId;   /* 结果项对应的节点 ID。 */
    int takeError;               /* 从集合取出该项的结果码。 */
    int itemError;               /* 该节点图片的采集结果码，非0表示无图片。 */
    unsigned width;              /* 图片像素宽，无图片时为0。 */
    unsigned height;             /* 图片像素高，无图片时为0。 */
    void* pixelmap;              /* 采集到的 PixelMap（native 指针），可能为空。 */
} UICAgent_ImageItem;

/*
 * 节点图片采集结果。回调接收方经 UICAgent_FreeImageResult 释放；
 * 已取出使用的 pixelmap 请在使用前将其置空，避免双重释放。
 */
typedef struct UICAgent_ImageResult {
    int submitError;             /* 请求受理结果。 */
    int overallError;            /* 回调上报的整体结果。 */
    UICAgent_ImageItem* items;   /* 结果项数组，按请求顺序排列。 */
    unsigned count;              /* 结果项数量。 */
} UICAgent_ImageResult;

typedef void (*UICAgent_ImageCallback)(UICAgent_ImageResult* result, void* userData);

/* 指令注入完成回调：result 为底层执行结果码。 */
typedef void (*UICAgent_CommandCallback)(int result, void* userData);

/* 全局手势事件回调：json 为拷贝副本，仅在本回调内有效，需要留存请自行拷贝。 */
typedef void (*UICAgent_GestureCallback)(const char* json, void* userData);

/* 自动演示选项：描述目标与超时，演示过程全部由特性接口自驱动。 */
typedef struct UICAgent_AutoDemoOptions {
    unsigned stepTimeoutMs;          /* 单步事件等待超时（毫秒），0 表示默认 5000ms。 */
    unsigned stepDelayMs;            /* 步骤间延时（毫秒），0 表示默认 1200ms；
                                        注入类步骤（点击、setText）的前一步不延时：
                                        注入与触发它的调用栈绑定。 */
    const char* clickTargetCompid;   /* 注入点击的跳转目标 compid。 */
    const char* pageMarkCompid;      /* 新页面识别特征 compid。 */
    const char* inputCompid;         /* 注入 setText 的目标输入框 compid。 */
    const char* inputText;           /* 注入的文本内容。 */
    const char* imageCompid;         /* 采集图片的目标 compid。 */
} UICAgent_AutoDemoOptions;

/*
 * 自动演示步骤进度。detail 为特性内静态英文文本（日志用途），回调后无需释放；
 * 步骤的本地化叙事文案由宿主按 step 序号在自身资源层维护，特性不持有UI文案。
 */
typedef struct UICAgent_DemoStep {
    int step;                    /* 步骤序号，1~8。 */
    int phase;                   /* 0=开始，1=完成，2=失败。 */
    UICAGENT_ErrorCode result;   /* 步骤结果码。 */
    const char* detail;          /* 步骤说明文本（英文日志文本）。 */
} UICAgent_DemoStep;

typedef void (*UICAgent_DemoProgressCallback)(const UICAgent_DemoStep* step, void* userData);

/*
 * 注入上下文提供者：由宿主适配层注册。交互命令注入在每次提交前调用 provider
 * 获取"调用时刻新鲜转换"的上下文句柄——注入管线要求活跃的窗口级上下文，
 * 缓存的句柄对注入不生效（采集与事件订阅不受此限制，使用锚点反查句柄即可）。
 * provider 在 UI 线程调用，返回的句柄仅本次注入内有效，宿主无须保证其生命周期。
 */
typedef void* (*UICAgent_ContextProvider)(void* userData);

/*
 * 注册注入上下文提供者。传入 nullptr 清除注册。须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_SetContextProvider(UICAgent_ContextProvider provider, void* userData);

/*
 * 设置本次注入调用使用的上下文句柄：宿主适配层在每个注入类桥接函数的
 * 调用栈内经NAPI新鲜转换后设置（经napi_ref缓存对象转换的句柄对注入无效）。
 * 句柄仅当次注入内有效；不设置时回退提供者或锚点反查。须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_SetInjectContext(void* contextHandle);

/*
 * 挂载锚点：在 NodeContent 上挂一个空锚点节点并反查 ArkUI 上下文（纯 C 路径），
 * 用于采集与事件订阅。重复 Attach 同句柄幂等；不同句柄先清理旧锚点再挂新
 * （替换式重挂）。该 NodeContent 同时作为重建节点的挂载目标。须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_Attach(void* nodeContentHandle);

/* 注销监听、停止自动演示、移除并销毁锚点、清理重建节点。幂等。须在 UI 线程调用。 */
UICAGENT_ErrorCode UICAgent_Detach(void);

/*
 * 同步采集控件树。结果由出参返回，调用方经 UICAgent_FreeTreeResult 释放。
 * 结果含生效配置回显与统计（体现开关与配置影响）。须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_CollectTreeSync(const UICAgent_TreeOptions* opts, UICAgent_TreeResult** result);

/*
 * 异步采集控件树，结果经回调在 UI 线程返回。回调收到的结果仅在回调执行期间
 * 有效，宿主需要留存时须在回调内自行拷贝；回调返回后由特性释放 json 副本，
 * 宿主不得对回调结果调用 UICAgent_FreeTreeResult（同步出参路径才需要）。
 * 须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_CollectTree(const UICAgent_TreeOptions* opts, UICAgent_TreeCallback cb,
    void* userData);

/*
 * 同步采集当前页面文本，结果为页面文本 JSON 堆副本，调用方经 UICAgent_FreePageText 释放。
 * 须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_CollectPageText(char** json);

/* 注入一次点击手势命令（坐标相对窗口，物理像素）。须在 UI 线程调用。 */
UICAGENT_ErrorCode UICAgent_InjectClick(float x, float y);

/*
 * 向 compid 目标提交控件命令（JSON 契约见文档）。特性内部解析最近一次采集树
 * 将 compid 映射为节点 ID 后经复合指令注入提交，完成经 cb 回调。
 * 须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_InjectCommand(const char* compid, const char* commandJson,
    UICAgent_CommandCallback cb, void* userData);

/* 注入 setText 指令的便捷封装，语义同 UICAgent_InjectCommand。须在 UI 线程调用。 */
UICAGENT_ErrorCode UICAgent_InjectSetText(const char* compid, const char* text,
    UICAgent_CommandCallback cb, void* userData);

/*
 * 按节点 ID 批量异步采集图片。可从任意线程提交，回调在目标 UI 实例的 UI 线程执行。
 * pixelmap 所有权移交回调接收方。
 */
UICAGENT_ErrorCode UICAgent_CollectImages(const unsigned long long* nodeIds, unsigned count,
    UICAgent_ImageCallback cb, void* userData);

/*
 * 以最近一次采集的页面文本与登记的图片重建原生文本/图片节点并挂载到指定
 * NodeContent（传空则使用当前 Attach 的内容）。须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_Rebuild(void* nodeContentHandle);

/* 注册页面变化事件订阅。须在 UI 线程调用。 */
UICAGENT_ErrorCode UICAgent_RegisterContentChange(const UICAgent_ChangeOptions* opts,
    UICAgent_ChangeCallback cb, void* userData);

/* 注销页面变化事件订阅，注销后回调不再到达。幂等。须在 UI 线程调用。 */
UICAGENT_ErrorCode UICAgent_UnregisterContentChange(void);

/*
 * 注册全局手势观察者。eventMask 为交互事件类型枚举按位或组合。
 * 须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_RegisterInteractionObserver(unsigned eventMask, UICAgent_GestureCallback cb,
    void* userData);

/* 注销全局手势观察者。幂等。须在 UI 线程调用。 */
UICAGENT_ErrorCode UICAgent_UnregisterInteractionObserver(void);

/*
 * 启动端到端自动演示（异步受理，立即返回）：采集定位 → 注入点击 → 等待页面
 * 变化 → 识别新页面 → 注入 setText → 采集文本与图片 → 原生节点重建。
 * 推进只发生在底层回调与超时任务内（事件驱动，禁轮询），
 * 每步进度经 cb 在 UI 线程上报。须在 UI 线程调用。
 */
UICAGENT_ErrorCode UICAgent_RunAutoDemo(const UICAgent_AutoDemoOptions* opts,
    UICAgent_DemoProgressCallback cb, void* userData);

/* 停止自动演示并清理内部状态。幂等，可在任意状态调用。须在 UI 线程调用。 */
UICAGENT_ErrorCode UICAgent_StopAutoDemo(void);

/* 结果内存释放：特性分配、调用方归还。 */
void UICAgent_FreeTreeResult(UICAgent_TreeResult* result);
void UICAgent_FreePageText(char* json);
void UICAgent_FreeImageResult(UICAgent_ImageResult* result);

#ifdef __cplusplus
}
#endif

#endif /* UIC_AGENT_H */
