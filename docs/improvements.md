# 项目现存不足批判性审计报告（基准版本：`eb63a43`）

本文档基于最新代码与文档状态（`eb63a43`），删除此前已解决事项的历史流水账，仅聚焦**当前代码库与交付文档中仍然真实存在的缺陷、半成品设计与值得商榷的工程辩护**，按“最新提交复核、架构层面、功能层面、界面与交互层面、文档与交付物层面”给出有代码依据的批判性分析。

---

## 一、对最新一轮提交（`e624fd9..eb63a43`）的直接批判

在 `e624fd9` 与 `eb63a43` 中，代码补充了三处细节：`CaseReportActions._run` 的 `ref.keepAlive()`、`RefreshIndicator` 的 `AsyncValue.guard(...)` 异常捕获，以及 `GET /reports/{id}/matches` 的 `BEGIN` 读快照。这些修补本身方向合理，但逐行核查即可发现三个明显问题：

1. **同一文件内不对称的半截修补与重复代码**：
   * 在 `app/lib/providers/case_state.dart` 中，`CaseReportActions._run`（第 222–233 行）加上了 `final link = ref.keepAlive();` 以防组件卸载中断进行中的状态失效刷新；但**紧挨着上方 30 行的 `CaseActions._run`（第 192–198 行，同样是 `AsyncNotifierProvider.autoDispose`）却完全没加 `keepAlive()`**，且两个类原封不动复制了一套 `_run` 模板代码。若表单组件在请求返回前卸载（例如会话切换或窗口重建），`CaseActions` 依然存在相同的生命周期截断隐患。
2. **把“刷新失败直接清空屏幕已有数据”固化成了测试用例**：
   * `app/lib/screens/collections.dart`（第 89–95、222–228 行）与新增测试 `failed list refreshes display a retry and recover`（`app/test/widget_test.dart` 第 177–212 行）暴露了一个典型的移动端反模式：当列表**已经成功加载并展示数据**后，用户触发下拉刷新，若遇到一次短暂网络抖动（如 `503`），`AsyncContent`（`app/lib/widgets/common.dart` 第 53–57 行）未检查 `value.hasValue`，**直接销毁屏幕上原有的整个列表，替换成空白报错页**。
   * 更糟糕的是，在宽屏左右分栏（`>= 600px`）下，此时左栏列表被清空变成 `Connection lost`，而右栏 `ReportDetail` / `ItemDetail` 却还挂着刚才选中的详情内容，左右视图状态当场割裂。成熟的列表刷新应在保留旧列表数据的同时通过 `SnackBar` 或顶部轻量错误条提示刷新失败。
3. **再次人为制造文档与答辩 PPT 的数据分裂**：
   * 上一轮刚将 `docs/presentation.pptx` 第 5 页测试指标与 `docs/testing.md` 对齐为 `21`；`eb63a43` 新增 2 条测试使 Flutter 测试变为 `23 passed（78.6% 覆盖率）`，却**不更新 `docs/presentation.pptx`（仍停留在 `21 Flutter tests passed`）**，反而在 `docs/testing.md` 第 28 行又写回“PPT 记录的是旧版本快照”，并把 `docs/improvements.md` 第 3 行强行标回旧提交 `a85ab3f`，导致正式交付物内部版本号与统计口径互相打架。

---

## 二、架构层面的现存不足

### 1. 前端状态层：丢弃写接口响应体 + 广播式 `invalidate` 刷新风暴
* **代码依据**：`app/lib/repositories/cases_api.dart` 第 137–139、161–177、184–198 行；`app/lib/providers/case_state.dart` 第 200–208、235–252 行。
* **问题分析**：
  * 后端 `POST /reports`、`POST /items`、`POST /reports/{id}/matches`、`POST /matches/{id}/actions` 均已在响应体中返回了完整的最新业务对象（含更新后的 `Candidate`、`FoundItem` 状态与 `notifications` 投递结果）。
  * 但客户端 `CasesApi` 的 `addReport`、`addItem`、`addCandidate`、`candidateAction` 全部声明为 `Future<void>`，**将服务端返回的最新 JSON 直接丢弃**；随后在 `CaseReportActions.act()` 中一口气暴力调用 5 个 `ref.invalidate(...)`（`candidatesProvider`、`reportProvider`、`reportsProvider`、`inventoryProvider`、`itemProvider`），每次点一个按钮都触发多路并发全量重拉。
  * 此外，`ReportList`、`ItemList`、`CandidateList`（`case_state.dart` 第 127–181 行）虽使用 `AsyncNotifier`，内部却只有 `build()` 方法，没有承担任何领域状态维护职责，读写职责分离不彻底。

### 2. `IndexedStack` 带来的“登录即后台全量预取”与“切回旧缓存”矛盾
* **代码依据**：`app/lib/main.dart` 第 70–120、211 行。
* **问题分析**：
  * 为保留表单草稿引入 `IndexedStack` 后，乘客或员工在登录成功的同一帧，隐藏在后台的第二个标签页（`CaseCollection` 或 `InventoryCollection`）也会立即挂载并发起 `/reports` 或 `/items` 网络请求。
  * 反过来，由于后台标签页常驻不销毁，当另一台设备（如运营方平板）推进了案件状态后，乘客从 `Report loss` 切到 `My cases` 标签页**不会触发数据重拉**，看到的依然是登录瞬间拉取的陈旧状态，只能依赖用户主动点击刷新。

### 3. 图片内存管理粗糙：全尺寸纹理解码 + 折叠即销毁重下
* **代码依据**：`app/lib/providers/case_state.dart` 第 162–165 行；`app/lib/widgets/item_details.dart` 第 87–108 行；`app/lib/screens/operator_review.dart` 第 143–152 行。
* **问题分析**：
  * `ItemPhoto` 在卡片内仅以 `height: 200` 展示缩略图，但 `Image.memory(bytes, height: 200)` 未设置 `cacheHeight` / `cacheWidth`，Flutter 引擎会将服务端返回的最高 `1600×1600` JPEG 按完整像素解码进显存。
  * `itemPhotoProvider` 为无缓存驻留策略的 `autoDispose`，而运营方候选卡片使用 `ExpansionTile`（折叠时默认销毁子 Widget），叠加服务端全局 `Cache-Control: no-store`（`server/main.py` 第 100–105 行），**运营方在同一案件下反复折叠、展开比对两三个候选物品照片时，每次展开都会重新走网络完整下载一遍图片字节**。

### 4. 后端事务提交与同步外部 HTTP 耦合导致的“部分成功”与线程占用
* **代码依据**：`server/main.py` 第 310–331 行；`server/notifications.py` 第 26–51、77–124 行。
* **问题分析**：
  * `act_on_match` 是同步路由函数（运行在 FastAPI/AnyIO 工作线程池中）。它先在 SQLite 写事务中提交案件与物品状态变更，紧接着**在返回 HTTP 响应前同步调用 `deliver()`**（内部每次新建 `httpx.Client(timeout=5.0)` 连接外部 Resend API，未复用连接池）。
  * **架构隐患**：
    1. **客户端感知的“部分成功（Partial Success）”歧义**：若 SQLite 状态已提交成功，但外部邮件请求耗时较长导致移动端断网或连接中断，客户端会收到请求失败报错，而服务端案件其实已经流转到了下一状态；
    2. **线程池饥饿风险**：第三方邮件接口一旦出现数秒级延迟，并发操作会直接占满同步工作线程。

### 5. SQLite 裸事务不一致、无版本迁移机制、磁盘重复读与认证防刷缺口
* **代码依据**：`server/db.py` 第 72–86 行；`server/main.py` 第 185–194、283–289 行；`server/schema.sql` 第 64–81 行；`server/transit.py` 第 133–144 行；`server/auth.py` 第 27–48 行。
* **问题分析**：
  * **事务管理边界分裂**：`connection()` 使用 `isolation_level=None`，写事务由上下文管理器发 `BEGIN IMMEDIATE`，而只读快照却由路由层手动裸写 `db.execute("BEGIN")` 且不写结束语句，完全依赖连接关闭时的隐式回滚清理。
  * **DDL 与一次性数据回填混写**：`schema.sql` 内置了 `BEGIN IMMEDIATE ... INSERT INTO case_events ... COMMIT` 历史回填逻辑，每次服务启动 `initialize()` 都无条件重跑整份脚本，缺少基于 `PRAGMA user_version` 的演进机制。
  * **每次请求重复读盘解析 JSON**：`catalog()` 和 `source_status()` 没有任何内存缓存，每次查询路线、校验报失单 `journey_id`、登记拾物都会重新打开并反序列化磁盘上的 `data/transit.json`。
  * **高开销密码哈希接口无速率限制**：`POST /auth/login` 对每次请求（含不存在的账号）执行 Argon2 校验以防计时枚举，但没有任何 IP/账号维度的限流或失败退避，恶意并发登录请求极易打满单机 CPU；同一账号可无限创建活跃 `sessions` 记录而无并发会话上限。
  * **路由单文件膨胀**：`server/main.py`（337 行）仍承载应用生命周期、中间件、异常处理及全部业务领域端点，未按领域拆分 `APIRouter`。

---

## 三、功能层面的现存不足

### 1. 业务状态机存在两处单向死胡同
* **代码依据**：`server/workflow.py` 第 87–115 行。
* **问题分析**：
  1. **`Verified / ReadyForReturn` 后无法释放库存**：一旦运营方核验通过（匹配 `verified`、案件 `ready_for_return`、物品 `reserved`），状态机唯一允许的下一步只有 `close`（确认物理归还）。现实业务中，若乘客到车站柜台现场查看实物发现并非本人失物，或超过保管期始终未领取（No-show），**系统没有任何动作能取消预约、将物品释放回 `stored` 状态以供其他案件匹配**，案件与实物会被永久锁死（除非伪造“已归还”结案，污染业务数据）。
  2. **`Suggested` 候选无法静默排除，且乘客无法自助撤回 `Open` 报失单**：后端 `reject` 仅允许从 `reviewing` 态触发（第 94 行）。无论是算法给出的低分误匹配，还是运营方手动关联后发现不符的 `suggested` 候选，**想要将其驳回就必须先点 `Contact passenger`（强制给乘客发一封邮件并把案件推进到 `Verifying`）**，无法在不惊动乘客的前提下直接排除候选。同时，乘客提交报失后若自行找回物品或填错线路，既不能修改也不能主动撤回关闭（`withdraw`）处于 `open` 状态的案件。

### 2. 匹配算法僵硬且浪费了既有领域数据
* **代码依据**：`server/matching.py` 第 7–34 行；`server/db.py` 第 11–27 行；`server/transit.py` 第 90–95 行。
* **问题分析**：
  * **类别与线路硬过滤“一票否决”**：`category` 与 `journey_id` 必须完全一致才计算分数。乘客与乘务员对跨界物品（如证件包算 `bag` 还是 `documents`、耳机保护壳算 `electronics` 还是 `other`）归类稍有差异即完全失配；模型与 GTFS 快照已保存 `stations` 停靠站序列，但匹配逻辑完全不考虑共线车站或折返区间（且内置合成线路 `demo-01..03` 仅录入了首末两站，未补齐如 `Monza` 等真实途经站）。
  * **违背物理时序的对称时间窗**：`abs(loss - found) <= 72h` 将“乘客丢失前 70 小时已被拾获”与“乘客丢失后 2 小时被拾获”按同一公式给分，未对 `found_at < occurred_at` 施加更严格的合理记忆误差窗口。
  * **纯词面匹配缺乏词形归一与意/英双语映射**：`keywords()` 仅过滤 12 个停用词后做集合精确交集，既不处理单复数（`key` vs `keys`、`zaino` vs `zaini`），也无法对齐米兰铁路高频的双语描述（游客填 `black backpack`，意大利员工填 `zaino nero`，文本相似度为 `0`）。

### 3. 运营效率、检索能力与留存清理缺口
* **代码依据**：`server/main.py` 第 141–157、196–210 行；`server/cleanup.py` 第 16–35 行；`server/notifications.py` 第 9–12 行。
* **问题分析**：
  * **运营方案件列表缺少候选信号聚合**：`GET /reports` 返回的列表不包含“待审候选数 / 最高匹配得分”。当存在几十条 `Open` 案件时，运营方看不出哪几条已经有 `95/100` 的高置信度推荐，只能盲点排查。
  * **库存过滤维度缺失、无分页、单子串搜索脆弱**：`GET /items` 不支持按物品状态（`stored` / `reserved` / `returned`）或存放点（`storage_location`）过滤；列表接口均无分页上限；搜索依赖 `instr(lower(...), lower(?)) > 0` 连续子串匹配，输入多个不相邻关键词（如 `"black bag"` 搜 `"black leather bag"`）即返回空结果。
  * **留存清理遗漏无主拾物**：`cleanup.py` 只删除 `closed` 报失单及其关联的 `returned` 拾物；对于长期无人报失认领的孤立 `found_items` 记录及照片没有任何超期清理或移交归档机制。
  * **通知邮件无脱敏案件标识**：邮件正文为完全固定的静态句子（不含公开类别、报失日期或短编号），提交过不止一笔报失的乘客收到邮件时无法判断是哪一件物品有了进展。

---

## 四、界面与交互（UI/UX）层面的现存不足

1. **刷新失败的破坏性空白态与宽屏分栏状态不一致**：
   * 如第一节所述，`AsyncContent`（`app/lib/widgets/common.dart` 第 53–57 行）在已有缓存数据但刷新报错时不保留旧视图，造成列表瞬间清空以及宽屏左列表报错、右详情仍驻留的视觉割裂。
2. **手动查找候选弹窗（`CandidateSearch`）搜索能力退化且布局尺寸僵硬**：
   * 在 `app/lib/screens/operator_review.dart` 第 379–483 行中，`CandidateSearch` 内部手写了一个简版 `TextField` 而未复用 `CollectionToolbar`，导致**主列表刚补齐的“一键清空搜索（`X`）”在弹窗里依然缺失**，同时弹窗也**不支持按物品类别（`Filter category`）过滤库存**。
   * 弹窗内容区写死 `SizedBox(width: 460, height: canAdd && _previewPhoto ? 520 : 360)`，且外层 `AlertDialog(scrollable: true)`、中层 `ListView`、底部照片预览 `SingleChildScrollView` 形成多层同向滚动嵌套，在手机横屏（高度不足 400px）或系统放大字体时体验局促。
3. **前端完全闲置了 `Journey.stations` 数据，表单时间交互不够直观**：
   * `app/lib/models/records.dart` 第 44–53 行解析了 `Journey.stations`，但在整个 `app/lib/` 业务界面中**没有任何一处读取过 `stations` 字段**。线路下拉框（`app/lib/screens/registration.dart` 第 207–223 行）既不显示途经站点，也不支持乘客按上下车车站名检索线路。
   * `Registration` 在登录瞬间即被 `IndexedStack` 挂载，`_when = DateTime.now()`（第 27 行）停留在登录时刻而非实际填表时刻；时间晚于当前时刻时仅弹底部 `SnackBar`（第 88–93 行），缺少表单内联错误反馈。
4. **列表信息密度、空状态引导、深色主题与多语言支持缺失**：
   * 案件与库存列表尚未展示丢失/拾获时间、物品类别图标、库存缩略图以及运营方待审候选徽章；
   * 空状态（`No cases yet` / `No items found`）仅为居中纯文字，无图标说明或快捷动作（如乘客端引导跳转“提交报失”）；
   * `app/lib/theme.dart` 与 `FormPane`（`common.dart` 第 75 行）多处硬编码 `Colors.white`，不支持系统深色模式；全界面硬编码英文文案，未支持意大利语/英语本地化切换（`DESIGN.md` 第 61 行亦标记为未决问题）。

---

## 五、文档与评审口径层面的不足

1. **交付物数据未闭环同步**：
   * [testing.md](testing.md) 第 28–33 行已更新为 `23 passed`（Flutter 覆盖率 `78.6%`），但同目录下的答辩演示文稿 [presentation.pptx](presentation.pptx) 第 5 页仍显示 `21 Flutter tests passed`。每次调整测试集后，应同步更新 PPT 指标页，而不是靠在文档里加免责声明维持两套不一致的数字。
2. **`improvement-review.md` 存在以“课程最低演示要求”遮蔽真实工程问题的倾向**：
   * 遵循 [AGENTS.md](../AGENTS.md) 控制原型范围、拒绝引入微服务或 AI 依赖是正确的；但在 [improvement-review.md](improvement-review.md) 中，将诸如“状态机在 `ReadyForReturn` 缺少库存释放路径”、“`Suggested` 候选必须先发邮件联系乘客才能驳回”、“同步邮件调用导致请求级部分成功歧义”等清晰的领域建模与架构边界问题，笼统归结为“满足课程第 14 页正向演示即可 / 等更大列表反馈再说”，容易在答辩深度追问时显得缺乏批判性思考。
   * 更严谨的文档姿态应当是：**明确区分“原型阶段有意不实现的范围”与“当前架构/状态机客观存在的局限性”**——代码保持精简克制，但在架构与设计分析中坦诚指出上述边界与生产化演进方案。
