# 项目架构、功能与交互深度复盘（含二轮审计与最终修复记录）

> **当前状态**：已完成对 `edf2757..d3d9bd5` 六次提交与 [improvement-review.md](improvement-review.md) 的批判性复核，并将审计发现的回归缺陷与高优改进全部落地验证（后端 **24 项测试通过 / 91% 覆盖率**，Flutter **21 项测试通过 / 76.7% 覆盖率**，静态分析 0 告警，演示文稿指标已同步）。

---

## 一、已完成修复的闭环清单

### 1. 架构与状态管理修复
* **会话过期与离线安全登出**：
  * `SessionState.signOut()`（`app/lib/providers/case_state.dart`）先清空本地会话状态，再 best-effort 请求 `/auth/logout`，解决断网或 Token 过期时无法退出的死锁。
  * `expireIfCurrent(token)` 比对请求携带的 Token 与当前活跃会话，避免旧会话迟到的 `401` 误清已切换的新账号；`MaterialApp` 绑定 `ValueKey(user?.token)` 自动清理过期时的受保护详情与弹窗。
* **按案件隔离运营方写状态（消除同角色跨案件错误串扰）**：
  * 新增 `caseActionsProvider(reportId)`（`app/lib/providers/case_state.dart`），将运营方在具体案件下的“手动添加候选 / 状态流转 / 邮件重试”与表单提交 `actionsProvider` 分离，彻底消除宽屏切换不同案件时错误横幅（`ErrorPanel`）跨案件穿透的问题。
* **响应式导航与跨标签独立选中保留**：
  * `RoleHome`（`app/lib/main.dart`）改为按标签页索引独立保存 `_selections`，既保证横竖屏跨越 `600px` 阈值时详情与分栏无缝衔接，又支持运营方在宽屏 `Cases` 与 `Inventory` 两个标签页之间来回对照查看而不丢失各自打开的详情。
* **消除后端候选列表 `2N + 1` 查询**：
  * `matches_for_report()`（`server/workflow.py`）改为按 `IN (...)` 批量读取关联 `found_items` 与 `notifications`，将数据库查询收敛为固定次数。

### 2. 功能与业务流程补齐
* **打通运营方案件状态筛选**：
  * 客户端 `CasesApi.reports()`、`reportsProvider` 与 `CaseCollection`（`app/lib/screens/collections.dart`）接入后端已有的 `GET /reports?status=` 参数，支持运营方按 `All statuses / Open / Verifying ownership / Ready for collection / Closed` 过滤案件。
* **手动候选“先看类别与照片、再确认关联”**：
  * `CandidateSearch`（`app/lib/screens/operator_review.dart`）在条目副标题显式展示物品类别（`Category`）、线路、拾获时间与存放点，并在选中条目后支持展开 **`Preview photo`**（内部复用 `ItemPhoto`，同样支持全屏双指缩放），避免在未看照片的情况下盲目添加错误候选。
* **前后端表单校验对齐**：
  * 员工端 `Observed features` 设为选填，描述与车上位置最大长度（`1200` / `160`）与服务端 `server/models.py` 对齐，并移除伪造 `FormatException` 的表单错误包装。

### 3. 界面与交互（UI/UX）修复
* **修复窄屏搜索框失步回归 Bug 并支持一键清空**：
  * `CollectionToolbar`（`app/lib/screens/collections.dart`）改为受控同步父级 `query` 状态，修复窄屏进入详情页卸载列表再返回后“搜索框变空但列表仍被过滤”的回归问题；输入或激活搜索时显示 **`Clear search`（`X`）** 按钮，支持一键恢复全量列表。
* **补齐窄屏物品详情刷新与移动端下拉刷新**：
  * `ItemDetail` 顶部补齐与 `ReportDetail` 对称的 `Refresh item` 按钮；案件列表与库存列表均支持 `RefreshIndicator` 下拉刷新。
* **列表视觉层级、照片缩放与顶栏角色标识**：
  * 案件与库存列表项统一接入彩色 `StatusBadge`；拾物照片支持全屏 `InteractiveViewer` 4 倍缩放检视；运营方详情页开放折叠式 `Case history`；顶栏 `AppBar` 新增当前角色徽章（`Passenger` / `Staff` / `Operator`，悬停/长按提示当前账号邮箱），降低多角色现场演示切换时的误操作风险。
* **文档与演示文稿一致性**：
  * 同步更新 [design.md](design.md)、[testing.md](testing.md)、[improvement-review.md](improvement-review.md) 与 [presentation.pptx](presentation.pptx) 第 5 页测试统计（`24 Backend tests passed` / `21 Flutter tests passed`）。

---

## 二、保留的原型边界与已知局限（供答辩问答准备）

以下设计取舍属于遵循 [AGENTS.md](../AGENTS.md) 课程范围、不盲目扩充架构复杂度的有意识边界，建议在答辩被问及时主动说明：

1. **状态机未包含“预约后逾期未领/现场核验不符释放库存”与“乘客自助撤回”**：
   * 当前状态机严格对应课程要求的四阶段正向闭环（`Open -> Verifying -> ReadyForReturn -> Closed`）及核验期驳回（`Verifying -> Open`）。真实生产落地需与 Trenord 确认线下保管期限与失物移交规则后，补充 `ReadyForReturn -> Open/Unclaimed` 释放 `reserved` 库存的补偿转移，以及长期无主 `found_items` 的归档清理策略。
2. **外部邮件在动作请求内同步投递**：
   * 当前在 SQLite 状态事务提交后同步调用 Resend HTTP 接口（5 秒超时），以便单机演示中操作员立即看到投递状态并测试手动重试；数据层已通过 `notifications` 表与 `Idempotency-Key`（24 小时去重窗口）与案件事务解耦，高并发场景下可平滑迁入异步后台任务队列。
3. **确定性规则匹配的召回边界**：
   * 自动推荐要求同 `category`、同 `journey_id` 且在时间窗内，公开描述采用词面 Jaccard 重合度（未引入跨语种词典、非对称时间衰减或真实车次交路数据）。原型通过“操作员全库搜索 + 预览照片手动关联候选”人工兜底跨类别或跨线路的边界案例。
4. **私有照片 `Cache-Control: no-store` 与 Web 预览定位**：
   * 照片接口保持 `no-store` 以防共享浏览器退出登录后残留磁盘缓存；放大预览直接复用内存字节。浏览器模式（`./dima web`）定位为快速开发与界面预览，多线程图片处理证据以 Android 原生 Dart Isolate 为准。
