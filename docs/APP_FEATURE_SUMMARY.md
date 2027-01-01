# TeleQueue 功能总结（对比报告用）

整理日期：2026-12-31。依据是目前的代码、测试记录、Proposal 和 FYP1 报告。

## 1. FYP1 已经写了，app 也做好了

| FR | 功能 |
| --- | --- |
| FR01 | 病人和医生用测试账号登录，看到各自的页面 |
| FR02 | 病人加入排队，不能重复加入 |
| FR03 | 按加入顺序排队，获批的 Priority 病人在前 |
| FR04 | 病人实时看到位置、审核状态和预计等待时间 |
| FR05 | 等待时可以取消排队 |
| FR06 | 医生叫下一位，同一时间只能有一个通话 |
| FR07 | 完成看诊，保存开始时间、结束时间和时长 |
| FR08 | 只有完成的通话才会更新 EMA |
| FR09 | 每次排队变化都有审计记录 |
| FR10 | 被叫到的病人才能进入视频（LiveKit） |
| FR11–FR12 | 病人申请 Priority Review 一次，医生批准或拒绝 |
| FR13–FR14 | 获批后重新排序，所有人的位置和时间一起更新 |
| FR15 | Emergency Help 说明，不会给优先 |

NFR07（审计）：每条记录都有操作者的 ID、角色和服务器时间。

## 2. FYP1 没写，FYP2 报告要补

FR16–FR20 已经留给 Sample MC，其他新功能可以从 FR21 开始编号。

| 功能 | 说明 | 建议放在 | 参考 |
| --- | --- | --- | --- |
| 医生在线/离线 | 可手动切换；断线 45 秒自动离线。Proposal 5.2 有写，FYP1 的 FR 没有 | FR、系统设计、测试 | [DOCTOR_STATUS.md](DOCTOR_STATUS.md) |
| 排队变化提醒和原因 | 顶部横幅；位置改变，或时间改变 5 分钟或以上才提醒。可引用问卷 Q8、Q12 | FR、UI | [UI_DESIGN.md](UI_DESIGN.md) |
| 前面有几人 | 用一排人像显示。Proposal 5.2 有写 | UI | [UI_DESIGN.md](UI_DESIGN.md) |
| 圆环等待时间 | 只显示分钟，慢慢倒数 | UI | [UI_DESIGN.md](UI_DESIGN.md) |
| 来电画面和铃声 | 医生叫号时出现 | FR、UI | [UI_DESIGN.md](UI_DESIGN.md) |
| 视频控制 | 静音、开关镜头、切换镜头、挂断 | UI、实现 | [STEP_05_VIDEO.md](STEP_05_VIDEO.md) |
| 医生的 History | 最近 50 次看诊 | FR、UI | [UI_DESIGN.md](UI_DESIGN.md) |
| Analytics 页 | 显示模拟实验的 Fixed 和 EMA 结果 | UI、评估 | [STEP_06_EVALUATION.md](STEP_06_EVALUATION.md) |
| Sample MC | 医生开，病人查看和下载 PDF（FR16–FR20、NFR09–NFR11） | FR、NFR、设计、测试 | [MC_FEATURE_REPORT_CHANGELOG.md](MC_FEATURE_REPORT_CHANGELOG.md) |
| 重试按钮 | FYP1 6.6 提过，现在已实现 | UI、测试 | [UI_DESIGN.md](UI_DESIGN.md) |
| 选医生页面 | 只有 Dr. A 能用，其他是 Coming Soon | UI、限制 | [UI_DESIGN.md](UI_DESIGN.md) |
| 医疗蓝主题和精简画面 | 截图全部换新 | UI | [UI_DESIGN.md](UI_DESIGN.md) |

## 3. 结果章节要写的数字

### 预测准确度（模拟数据，S01–S05）

| 方法 | MAE（分钟） | MBE（分钟） |
| --- | ---: | ---: |
| Fixed | 6.72 | -5.64 |
| EMA（alpha 0.1） | 6.57 | -5.18 |

两者很接近，EMA 在 50 次里有 26 次比较好，**不能写成 EMA 明显比较好**。两个方法都低估了等待时间。详情在 [STEP_06_EVALUATION.md](STEP_06_EVALUATION.md)。

### 更新延迟（NFR03）

150 次测量：中位数 66 毫秒，95% 在 87 毫秒内，最慢 104 毫秒。**只限本地测试环境**，没有网络延迟。详情在 [UPDATE_LATENCY.md](UPDATE_LATENCY.md)。

### 自动测试

| 测试 | 结果 |
| --- | --- |
| 服务器 | 88 项全部通过 |
| App | 77 项全部通过 |
| iPhone 模拟器 | 5 个流程全部通过 |

## 4. 限制和还没做的

- **没有保存预测和实际等待时间来对比**：Proposal 5.2 有写，app 没做，只在模拟实验里完成。
- **任何一方挂断都会结束看诊**：和 FYP1 写的"医生完成通话"不同，要说明。
- **离线时间没有算进预测模型**，也没有算进评估。
- **没有部署到正式 Firebase**，目前靠本地模拟环境运行。
- **提醒只在 app 打开时出现**，没有锁屏推送通知。
- **只有一位模拟医生**，多医生是未来工作。
- **可用性测试还没做**，要先确认 supervisor 或伦理批准。
- **Sample MC 和 Priority Review 需要 supervisor 确认**，确认前不要写成已批准。

## 5. 对比清单

- [ ] FR 表：加入 FR16–FR20（Sample MC）和 FR21 之后的新功能
- [ ] NFR 表：加入 NFR09–NFR11
- [ ] 系统设计：加入在线/离线、排队变化提醒和 Sample MC
- [ ] UI 章节：全部截图换成蓝色的新画面
- [ ] 测试章节：更新测试数量，加入延迟结果
- [ ] 评估章节：写入 MAE、MBE，并说明 EMA 和 Fixed 很接近
- [ ] 限制和未来工作：写入第 4 部分的内容
