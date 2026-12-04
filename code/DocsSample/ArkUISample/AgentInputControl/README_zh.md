# 交互事件Agent输入管控（AgentInputControl）

## 介绍

本示例对应《交互事件Agent输入管控》开发指南，展示组件Agent输入管控级别设置，以及节点敏感输入监听的使用方法。

## 效果预览

| 交互事件Agent输入管控示例 |
| --- |
| <img src="screenshot/effect.png" width="320" /> |

## 具体实现

1. 在目标组件上设置agentControlMode属性，取值AgentControlMode.ALLOW（允许Agent输入，默认）或AgentControlMode.DENY（阻止Agent输入）；传入undefined或不设置该属性时，组件默认允许Agent生成事件。

2. 通过UIContext的getUIObserver()获取UIObserver，调用onNodeSensitiveInput为指定节点注册敏感输入监听，在事件分发前收到回调；回调的NodeSensitiveInputInfo中，isAgent区分Agent输入与其余输入，type区分触摸、鼠标、按键事件。

3. 调用offNodeSensitiveInput注销监听：传入原回调移除指定回调，不传回调移除该节点全部敏感输入监听。

## 使用说明

1. 进入"设置Agent输入管控策略"页面，点击按钮切换目标组件的管控级别（ALLOW、DENY、undefined），Agent输入被DENY阻止时，人工输入仍可触发目标组件的点击回调。

2. 进入"监听节点的Agent输入事件"页面，点击"注册监听"后操作"被监听节点"，可在日志中观察到输入尝试的上报；Agent输入被DENY阻止时，监听仍可感知该次尝试。

3. 点击"注销指定回调"移除单个回调，点击"注销该节点的全部敏感输入监听"移除该节点全部监听。

## 工程目录

```
entry/src/main/ets/
|---entryability
|---pages
|   |---Index.ets                                    // 应用主页面
|   |---AgentControlModeExample                      // 设置Agent输入管控策略
|   |       |---AgentControlModeExample.ets
|   |---NodeSensitiveInputExample                    // 监听节点的Agent输入事件
|   |       |---NodeSensitiveInputExample.ets
```

## 相关权限

ohos.permission.CONTROL_COMPONENT（system_basic级别，系统授权），已在module.json5中声明。

## 依赖

不涉及。

## 约束和限制

1. 本示例仅支持标准系统上运行。

2. 本示例为Stage模型，涉及的接口从API版本26.1.0开始支持。

## 下载

如需单独下载本工程，执行如下命令：

```
git init
git config core.sparsecheckout true
echo code/DocsSample/ArkUISample/AgentInputControl > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```