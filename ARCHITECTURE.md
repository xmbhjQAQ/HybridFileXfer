# HybridFileXfer 架构详解

本文档从工程结构、运行时组件、协议与线程模型三个维度，系统说明 `HybridFileXfer` 的整体架构与关键实现。

## 1. 项目目标与核心思路

`HybridFileXfer` 的目标是提升手机与电脑之间的大文件/多文件传输速度。

核心手段：

- 同时利用多条 I/O 通道（USB_ADB、Wi-Fi、双 WLAN、以太网等）。
- 将“控制命令”与“数据传输”分离：1 条控制通道 + N 条传输通道。
- 对文件进行固定大小分块（1MB），由多线程并行收发。
- 接收端按块顺序归并写入，降低乱序写盘带来的性能损耗。

## 2. 仓库分层与模块职责

仓库是一个多端工程，按职责可分为 4 层：

1. 安卓端（服务端 + 可选客户端 UI）
- 路径：`HybridFileXfer-Android/`
- 作用：
  - 暴露手机文件系统访问能力（普通模式/Root/ADB via Shizuku）。
  - 启动 `HFXServer`，监听控制与数据连接。
  - 提供双栏文件管理 UI（`TransferActivity`）。

2. 电脑端 Java 客户端
- 路径：`HybridFileXfer-PC/`
- 作用：
  - CLI 参数解析（`-c/-s/-d`）。
  - 建立控制通道，协商传输通道。
  - 执行上传/下载、目录浏览、删除、建目录等操作。

3. 启动器层（Windows）
- 路径：`HybridFileXferLauncher/`（C#）与 `HybridFileXfer-PC/start.c`（历史 C 启动器）
- 作用：
  - 帮助用户启动 Java 客户端并传递参数。
  - 在历史方案中可自动下载内置 JDK。

4. 脚本层
- 路径：`script/`
- 作用：
  - 快速执行 ADB 转发、按网络直连启动、手机对手机转发等操作。

## 3. 共享核心：协议与传输引擎

安卓端与 PC 端共享同一套“传输引擎设计”，主要在 `core` 包中。

关键抽象：

- `HFXService`：收发流程骨架，封装 `sendFiles/receiveFiles`。
- `HFXClient`：客户端控制循环，处理控制命令并驱动传输。
- `HFXServer`（安卓端）：服务端握手、通道接入、控制命令响应。
- `TransferConnection`：单条传输链路状态（名字、流量统计、通道对象）。
- `DataByteChannel`：二进制读写封装，替代 `DataInputStream/ObjectStream`。

设计意图：

- 控制平面（Control Plane）专注元数据和状态机。
- 数据平面（Data Plane）专注高吞吐文件块搬运。

## 4. 端到端运行时流程

## 4.1 启动与连接阶段

1. 手机端在 `MainActivity` 选择模式、网卡、缓冲区参数并启动服务。
2. 安卓端 `HFXServer.startServer` 绑定端口（默认 5740），等待客户端连接。
3. PC 端 `Main` 解析参数：
   - `-c adb`：先执行 `adb forward tcp:5740 tcp:5740`，后连 `127.0.0.1:5740`。
   - `-c <IP>`：直接连目标 IP。
4. 控制通道建立后，双方进行：
   - 协议头校验（`HFXC`）。
   - 版本号校验（`VERSION_CODE = 300`）。
5. 服务端下发“已选网卡列表”（每个网卡一条数据通道目标地址）。
6. 客户端逐条连接传输通道，服务端逐条 `accept` 对应连接。
7. 双方协商缓冲区数量并分配内存。
8. 交换对端文件系统信息与主目录，连接完成。

## 4.2 控制命令阶段

控制通道命令由 `ControllerIdentifiers` 定义：

- `LIST_FILES`
- `DELETE_FILE`
- `MKDIR`
- `REQUEST_RECEIVE`（通知对端准备接收）
- `REQUEST_SEND`（通知对端准备发送）
- `SHUTDOWN`

客户端（PC）在 `HFXClient.start()` 中循环读取并执行命令处理器。

## 4.3 文件传输阶段

传输标识由 `TransferIdentifiers` 定义：

- `FILE` / `FOLDER`：数据块或目录元信息
- `EOF`：单通道结束
- `END_OF_INTERRUPTED` / `END_OF_READ_ERROR` / `END_OF_WRITE_ERROR`：故障终止信号

数据以 `FileBlock` 表示，包含：

- `fileIndex`（跨文件顺序）
- `index`（文件内块序号）
- `path`、`lastModified`、`totalSize`
- `ByteBuffer data`

## 5. 并发模型与性能策略

## 5.1 发送侧模型

- 1 个读线程：`ReadFileCall`
  - 递归遍历文件树。
  - 文件按 1MB 切块压入共享队列。
- N 个发送线程：`SendFileCall`
  - 竞争消费分块并写入各自网络通道。
- 1 个速率监控线程：`SpeedMonitorThread`
  - 按通道汇报实时流量。

## 5.2 接收侧模型

- N 个接收线程：`ReceiveFileCall`
  - 从各通道读取分块，推入各自队列。
- 1 个写线程：`WriteFileCall`
  - 从所有队列头部挑选“全局最小块”写盘（多路归并思想）。
  - 尽可能保持顺序写，提高机械盘表现。

## 5.3 缓冲区与内存策略

- 块大小固定：`FileBlock.BLOCK_SIZE = 1MB`。
- 双端都维护 `LinkedBlockingDeque<ByteBuffer>` 缓冲池复用内存。
- 任何一端缓冲分配失败会触发 OOM 协议分支，中止连接并提示调小块数。

## 6. Android 端架构细节

关键组件：

- `MainActivity`
  - 模式选择（普通/Root/ADB-Shizuku）。
  - 网卡选择与状态展示。
  - 启动/停止服务，进入传输页面。
- `IOService` + AIDL `IIOService`
  - 提供文件系统操作给传输层调用。
  - 支持独立进程与 Shizuku 用户服务绑定。
- `HFXServer`
  - 协议握手、通道管理、控制命令转发、传输触发。
- `TransferActivity`
  - 双栏文件管理器（本地/远端）。
  - 执行上传下载、创建目录、书签跳转等。

权限模型：

- Android 11+ 使用 `MANAGE_EXTERNAL_STORAGE`。
- Root/ADB 能力通过 Shizuku UID 校验区分。

## 7. PC 端架构细节

入口与实现：

- `Main`
  - 参数解析、`adb forward`、客户端生命周期。
- `JdkHFXClient`
  - `HFXClient` 的 JDK 实现。
  - 使用 `ByteBuffer.allocateDirect` 做本地缓冲。
- `JdkReadFileCall` / `JdkWriteFileCall`
  - 本地文件读取与写入的 JDK 适配层。
- `messages_*.properties`
  - 多语言 CLI 文本。

PC 端本质是“协议客户端 + 本地文件系统适配器”。

## 8. 启动链路（Windows）

可用路径：

1. 直接运行 `java -jar HybridFileXfer.jar ...`
2. 运行 C# 启动器（`HybridFileXferLauncher`）
3. 运行批处理脚本（`script/start-by-adb.bat`、`start-by-network.bat`）
4. 旧版 `start.exe` / `start.c` 流程（包含自动 JDK 下载逻辑）

## 9. 错误处理与容错

传输层故障分类：

- 通道异常（网络中断/EOF）
- 文件读错误（源端读取失败）
- 文件写错误（目标端写入失败）
- 内存不足（本地或远端缓冲分配失败）

策略：

- 通过控制/数据协议发送终止标志，通知对端同步停机。
- 释放缓冲池与通道资源，避免泄露。
- 在 UI/CLI 给出通道粒度和总任务粒度的错误反馈。

## 10. 当前架构优点

- 性能导向：多通道并行 + 分块流水线，吞吐上限高。
- 分层清晰：控制与数据分离，协议边界明确。
- 跨端一致：Android/PC 共享传输语义，行为一致性好。
- 可扩展：通道数量由网卡选择决定，适应不同网络拓扑。

## 11. 当前架构约束与已知风险

1. 双端 `core` 逻辑存在重复实现，维护成本偏高。
2. 自定义二进制协议无加密与鉴权，默认信任局域网环境。
3. 仓库包含部分编译产物（jar/exe/out），不利于源码仓库整洁。
4. CLI 参数路径有历史兼容与实现细节耦合，需持续回归测试。

## 12. 演进建议（按优先级）

1. 抽取共享 core 模块
- 将公共协议与传输核心提炼为独立库，减少双端重复代码。

2. 协议增强
- 增加握手鉴权（口令/短期 token）。
- 可选 TLS 或局域网加密模式。

3. 可观测性
- 增加结构化日志与传输会话 ID。
- 增加端到端统计导出（峰值/均值/失败原因分布）。

4. 工程治理
- 清理构建产物入库问题，完善 `.gitignore`。
- 增加跨端协议兼容性测试与压力测试。

---

如果你要继续完善文档，我建议下一步补两块：

- 一张“控制/传输时序图”（连接、协商、上传、异常分支）。
- 一张“线程与队列拓扑图”（读线程、N 发线程、N 收线程、写线程、缓冲池）。
