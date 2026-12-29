<h1 align="center"><img src="DayPerk/Sources/Assets.xcassets/AppIcon.appiconset/512.png" width="96" alt="偷闲应用图标"><br>偷闲 · DayPerk</h1>

<h3 align="center">今天是你赚了，还是班赚了？</h3>

<p align="center">无偿加班了多久 摸鱼赚回了多少 一眼看清</p>
<p align="center">把工资折成时间价值 在 Mac 菜单栏算一笔自己的账<br>工作时记工时 休息时停一下 还可以防止电脑自动息屏和休眠</p>

<p align="center">
  <a href="#vii-构建与许可"><img src="https://img.shields.io/badge/macOS-14.5%2B-303A46?style=flat-square&amp;logo=apple&amp;logoColor=white" alt="macOS 14.5 及以上"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-PolyForm_Strict_1.0.0-30CBE8?style=flat-square" alt="PolyForm Strict 1.0.0 源码公开许可"></a>
  <a href="#vi-隐私保护"><img src="https://img.shields.io/badge/Data-Stays_on_your_Mac-303A46?style=flat-square&amp;logo=apple&amp;logoColor=white" alt="个人数据保存在本机"></a>
  <a href="README.md"><img src="https://img.shields.io/badge/Read_in-English-30CBE8?style=flat-square" alt="English README"></a>
</p>

<p align="center"><img src="docs/images/zh-CN/clockout-demo.webp" width="430" alt="点击下班，看看今天摸鱼赚了多少"></p>

[I. 工作计时](#i-工作计时与时间价值) · [II. 薪酬规则](#ii-按地区选择薪酬规则) · [III. 日历与休假](#iii-工作日历与发薪安排) · [IV. 统计与备份](#iv-收入与工时统计) · [奖励目标](#6-给赚回的时间设个奖励) · [V. 外观与语言](#v-外观与语言) · [VI. 隐私保护](#vi-隐私保护) · [VII. 构建与许可](#vii-构建与许可)

## I. 工作计时与时间价值

### 1. 别光顾着上班 看看今天赚回了多少

工作时开计时，休息时停一下。同样拿一天工资，摸鱼的时间是你赚回来的，多搭的时间是你倒贴的。「今日价值差额」把这笔时间账折成金额，看看今天这班到底谁赚了。

<p align="center"><img src="docs/images/zh-CN/dashboard.webp" width="430" alt="主面板展示模拟收入、计时和今日价值差额"></p>

### 2. 多干的那些时间 有多少是在白干

加班费单独估算，无偿多干的时间也有记录。白干了多久，一眼就知道。

加班日薪和倍率都能自定，单独算清加班费。

| 登记加班与无偿加班 | 下班前的绿灯 |
| --- | --- |
| <img src="docs/images/zh-CN/overtime-summary.webp" width="430" alt="模拟加班记录与无偿加班提醒"> | <img src="docs/images/zh-CN/departure-surplus.webp" width="430" alt="模拟今日价值差额亮起绿灯"> |

#### 2.1. 今天先撤 看看赚回了多少

收工时结算今天的得失，赚回时间就放一场小礼花 🎉

| 下班结算与礼花 | 无偿加班的账也记清楚 |
|:--:|:--:|
| <img src="docs/images/zh-CN/clockout-demo.webp" width="430" alt="下班动画：点击下班，结算今日得失，礼花落下"> | <img src="docs/images/zh-CN/early-clockout-loss.webp" width="430" alt="无偿加班的时间价值损失用红色显示"> |

### 3. 防休眠与工作计时

防止 Mac 自动息屏和休眠，也能按作息自动开始或暂停计时。

<p align="center"><img src="docs/images/zh-CN/automation-settings.webp" width="790" alt="咖啡因和工作计时的独立联动开关"></p>

## II. 按地区选择薪酬规则

### 1. 社保公积金的功课 帮你先做一遍

北上广深杭的个税、社保与公积金方案已经备好，帮你估算工资到手多少。

<p align="center"><img src="docs/images/zh-CN/payroll.webp" width="900" alt="五城缴费方案与个人薪酬配置，金额均为模拟数据"></p>

#### 1.1. 年终奖和额外收入 也别漏算了

年终奖、额外收入也能计入时间价值，收入和扣款一起看清楚。

按入职时间折算年终奖时，先选入职日期和计税方式，再填奖金工资基数和全年奖金月数。下方可对比两种计税方式的税额。

| 选择计费口径 | 到手工资明细 | 年终奖折算 |
| --- | --- | --- |
| <img src="docs/images/zh-CN/rate-options.webp" width="330" alt="用模拟金额查看计费口径"> | <img src="docs/images/zh-CN/salary-breakdown.webp" width="330" alt="模拟到手工资的收入与扣款明细"> | <img src="docs/images/zh-CN/annual-bonus.webp" width="330" alt="用模拟入职日期查看奖金折算"> |

### 2. 换个地方上班 不必从零填表

下表列出 2026 年 12 月可选的薪酬预设。没有可用的已核实规则时，应用会隐藏相关预设。你可以继续使用已保存的配置，也可以创建自定义模板。

| 国家和地区 | 内置城市 |
| --- | --- |
| 中国大陆 | 北京、上海、广州、深圳、杭州、南京、苏州 |
| 香港 | 香港 |
| 澳门 | 澳门 |
| 新加坡 | 新加坡 |
| 马来西亚 | 八打灵再也、吉隆坡、乔治市、新山、莎阿南、亚庇、古晋 |
| 泰国 | 曼谷、清迈、普吉、芭提雅、孔敬，以及其他城市 |
| 越南 | 河内、胡志明市、岘港、海防、芹苴，以及其他城市 |
| 菲律宾 | 马尼拉、奎松市、马卡蒂、宿务市、达沃市，以及其他城市 |
| 新西兰 | 奥克兰、惠灵顿、基督城、汉密尔顿、但尼丁 |
| 美国 | 洛杉矶、旧金山、圣何塞、圣迭戈、帕洛阿尔托、山景城、森尼韦尔、库比蒂诺、圣克拉拉、门洛帕克、华盛顿特区、迈阿密、波士顿、剑桥、休斯敦、达拉斯、奥斯汀、纽约市、布法罗、西雅图 |
| 加拿大 | 卡尔加里、埃德蒙顿、红鹿市、温哥华、素里、本拿比、维多利亚（不列颠哥伦比亚）、温尼伯、布兰登、蒙克顿、圣约翰、弗雷德里克顿、圣约翰斯、康塞普申湾南、哈利法克斯、布雷顿角（悉尼）、耶洛奈夫、海里弗、伊魁特、兰金因莱特、多伦多、渥太华、密西沙加、汉密尔顿、滑铁卢、夏洛特敦、萨默赛德、蒙特利尔、魁北克市、拉瓦尔、加蒂诺、萨斯卡通、里贾纳、怀特霍斯、道森，以及其他城市 |
| 荷兰 | 阿姆斯特丹、鹿特丹、海牙、乌得勒支、埃因霍温，以及其他城市 |
| 西班牙 | 马德里、巴塞罗那、瓦伦西亚、塞维利亚、马拉加、萨拉戈萨 |
| 德国 | 柏林、汉堡、慕尼黑、法兰克福、科隆、斯图加特、莱比锡 |
| 法国 | 巴黎、里昂、马赛、图卢兹、里尔、斯特拉斯堡 |
| 日本 | 东京、大阪、名古屋 |
| 韩国 | 首尔、釜山、仁川 |

每年的税费和社保逐项采用已公布的新标准。缺少新标准的项目沿用最近一期标准估算，并在方案详情中注明。请用工资单核对估算结果。

#### 2.1. 换个地方上班 账也能接着算

以下截图使用模拟数据。

| 北京 · 中国大陆 | 新加坡 |
|:--:|:--:|
| <img src="docs/images/zh-CN/case-mainland-china.webp" width="430" alt="北京薪酬方案，基本月工资人民币114514，适用中国大陆个税社保公积金规则"> | <img src="docs/images/zh-CN/case-singapore.webp" width="430" alt="新加坡薪酬方案，基本月工资新加坡元114514，适用当地税费与CPF规则"> |
| 名古屋 · 日本 | 首尔 · 韩国 |
| <img src="docs/images/zh-CN/case-japan.webp" width="430" alt="名古屋薪酬方案，基本月工资日元114514，适用日本缴费规则"> | <img src="docs/images/zh-CN/case-seoul.webp" width="430" alt="首尔薪酬方案，基本月工资韩元114514，适用当地税费与社会保险"> |
| 香港 · 中国香港 | 澳门 · 中国澳门 |
| <img src="docs/images/zh-CN/case-hong-kong.webp" width="430" alt="香港薪俸税与强积金配置，基本月工资港元114514"> | <img src="docs/images/zh-CN/case-macau.webp" width="430" alt="澳门职业税与社会保障基金配置，基本月工资澳门元114514"> |

#### 2.2. 工资怎么发 就怎么记

时薪、月薪、年薪等多种计薪方式都支持。

### 3. 自定义薪酬规则

在薪酬设置中打开「薪酬结构模板」，按国家、省州、城市找方案；保存和导出的结构保留税率、缴费比例及公式，不带个人工资金额。直接关闭模板库会保留尚未保存的薪酬修改。

<p align="center"><img src="docs/images/zh-CN/payroll-templates.webp" width="900" alt="地区模板与个人配置"></p>

#### 3.1. 额外收入 一起算进去

人才补贴、自己填写的公积金提取额，都能添加为额外收入。

| 收入项目 | 到手合计 |
| --- | --- |
| <img src="docs/images/zh-CN/regional-benefit-settings.webp" width="620" alt="多项额外收入及各自的计算选项"> | <img src="docs/images/zh-CN/regional-dashboard.webp" width="430" alt="模拟工资与额外收入合计"> |

在薪酬设置的官方来源区，已保存的英格兰、威尔士及北爱尔兰 2026–27 雇员方案可从 [HMRC](https://www.gov.uk/guidance/rates-and-thresholds-for-employers-2026-to-2027) 刷新个税档位、A 类雇员国民保险和学生贷款门槛。刷新只更新草稿，应用配置后才生效。其他方案使用内置规则。刷新节假日时会一起检查去年、今年和明年。中国大陆沿用 holiday-cn，英国、日本、香港、法国和新加坡使用政府数据源，德国、西班牙、意大利和荷兰读取 [OpenHolidays 数据文件](https://github.com/openpotato/openholidaysapi.data)（[ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/)）。其他地区使用本地参考日历。缺少某年数据时保留该年的原日历，手动排班始终优先。薪资和工时仅在本机计算。

开发者可通过 Info.plist 分别设置 HTTPS 地址 `DAYPERK_HOLIDAY_BASE_URL` 和 `DAYPERK_PAYROLL_BASE_URL`。前者提供 `holidays/{国家代码}/{年份}.json`，大陆使用 ChinaHolidayPlan，其他地区使用 RegionalHolidaySnapshot。后者提供 `payroll/v2/catalog.json`，与内置 PayrollCatalog 格式相同。留空时使用上述默认来源。

## III. 工作日历与发薪安排

### 1. 大小周还是轮班 都按你的节奏来

大小周、轮班、每周五提前下班，或隔周活动日，都能按实际作息安排。赶工时可设置调休上班，之后再安排调休休假。

| 循环作息 | 日历与逐日加班倍率 |
| --- | --- |
| <img src="docs/images/zh-CN/work-cycle.webp" width="520" alt="可编辑的循环工作日"> | <img src="docs/images/zh-CN/calendar.webp" width="520" alt="节假日、常规休息与不同倍率的加班日期"> |

<p align="center"><img src="docs/images/zh-CN/schedule-rules.webp" width="790" alt="每周和隔周的时间规则，可调整优先级"></p>

#### 1.1. 该休息的日子 别记成了上班

节假日和休息日放在同一本日历里，加班也有记录。

#### 1.2. 凌晨收工 还算昨天那班

工作开关一直开启时，跨过「一天开始时间」也继续记在原工作日。关闭后，在设置的防误触时长内重开仍接着原日；超过该时长再开，才按新的工作日计费。

<p align="center"><img src="docs/images/zh-CN/date-schedule.webp" width="790" alt="为单独日期设置跨夜班次与休息时间"></p>

### 2. 发薪日快到了 该盼哪天一眼就知道

设好发薪日期，浮窗随时可见；发薪日开工，还有小小庆祝。

<p align="center"><img src="docs/images/zh-CN/payday-demo.webp" width="430" alt="发薪日庆祝动画：发工资啦，气球与礼花在浮窗内播放"></p>

<p align="center"><img src="docs/images/zh-CN/payday-settings.webp" width="790" alt="固定日期、月底发薪与休息日提前的设置"></p>

### 3. 连着休 分段改

整段选日期，分段调整半天、带薪或无薪。带薪休假默认按实际免除的工时计入差额，休假期间工作会抵扣这笔收益。每段可单独设置。所选日期里至少要有一个排班工作日。用单日安排覆盖已登记的休假前，应用会请你确认。

<p align="center"><img src="docs/images/zh-CN/leave-calendar.webp" width="790" alt="日历圆圈和连线保留整段，选中样式单独表示当前分段"></p>

<p align="center"><img src="docs/images/zh-CN/leave-range-editor.webp" width="790" alt="带薪、无薪与分段休假登记"></p>

## IV. 收入与工时统计

### 1. 忙了一周 到底有没有把时间赚回来

按日、周、月翻看工时和收入，点定位回到当前，也能导出 Excel。公共假期、调休、加班和请假标在日期下方，月报按周汇总。同一天有多项安排时，标记并排显示。

<table>
<tr><th width="50%">日报</th><th width="50%">周报</th></tr>
<tr><td><img src="docs/images/zh-CN/daily-statistics.webp" width="520" alt="展示模拟金额的日报"></td><td><img src="docs/images/zh-CN/statistics.webp" width="520" alt="展示模拟工时与金额的周报"></td></tr>
</table>

<p align="center"><img src="docs/images/zh-CN/monthly-statistics.webp" width="900" alt="按周汇总的模拟月报"></p>

点相机可隐藏薪资和实际工时。也可在「语言与设置 → 菜单栏」开启「下班后自动进入展示模式」。关闭当前浮窗或设置窗口、退出应用时，展示模式自动结束。休假当天的差额、带薪休假收益和相关周月汇总也会隐藏。展示模式下，奖励目标的历史进度和已有目标的金额也会隐藏。退出展示模式后可修改目标金额。

<p align="center"><img src="docs/images/zh-CN/statistics-showcase.webp" width="900" alt="展示模式保留期望工时与可分享的金额差额，敏感数值用 X 遮盖，数据均为虚构"></p>

<p align="center"><img src="docs/images/zh-CN/dashboard-showcase.webp" width="430" alt="浮窗展示模式下的普通工作日"></p>

### 2. 时间都花在哪儿了

工作、开会、休息各占多久，一张图就能看清；时间线还能回看各个时段。状态和颜色可以自己定。

开启「记录在岗状态」后，至少有两个可用的工作状态且有工时可转移时，浮窗和「数据修正与补录」底部会显示「重新分配」。下拉菜单从左到右显示状态色标、对齐的时长和状态名。选两个状态后拖动分界点，只有工时发生转移时，才会出现指向工时增加一侧的箭头。「全部转入」按箭头方向转移全部可用工时，保存后生效。也可以用左右键按分钟微调，或直接输入要转移的时长。总工时和收入不变。在「语言与设置 → 菜单栏」选择新增工时默认计入的状态。减时依次扣手动新增、未分配和最近的工作时间，休息时间不变。加回时优先恢复原分配。时间线保留原始记录，统计图和 Excel 显示调整后的分配。

<p align="center"><img src="docs/images/zh-CN/work-status-settings.webp" width="900" alt="在岗状态开关、状态类型、颜色与排序手柄"></p>

| 浮窗切换状态 | 查看时间分布 |
| --- | --- |
| <img src="docs/images/zh-CN/work-status-panel.webp" width="430" alt="浮窗底部的彩色工作状态选择"> | <img src="docs/images/zh-CN/work-status-report.webp" width="620" alt="工作状态时长、占比与时间线，使用模拟记录"> |

### 3. 记错了改一下 以前的收入也能补

在「数据修正与补录」里，工时和排班上方会显示所选日期。工时格式有误时，差额和金额显示为「—」。批量覆盖排班需要确认。在「历史收入」中，中国大陆可分别补录工资薪金和劳务报酬。其他地区选中月份后，会自动带出当前地区和币种下该月已存的工资单。

| 按日期修正工时与作息 | 补录历史收入 |
| --- | --- |
| <img src="docs/images/zh-CN/today-correction.webp" width="520" alt="从日历选择日期，修正实际工时或应工作时间"> | <img src="docs/images/zh-CN/history-window.webp" width="520" alt="补录虚构历史收入"> |

### 4. 把这一周的账带走

点下载图标，选择范围、汇总单位和字段，预览后导出 Excel。表格可滚动、缩放，并调整颜色、字号和行距；点饼图图标可完整预览时间分布，缩放查看后保存图片。

<p align="center"><img src="docs/images/zh-CN/report-export-options.webp" width="620" alt="报表导出弹窗，可选日期范围、汇总单位、文件格式和字段"></p>

<p align="center"><img src="docs/images/zh-CN/report-image-preview.webp" width="620" alt="完整图片预览，支持缩放查看和保存到本地"></p>

### 5. 换台 Mac 账本也跟着走

配置、工时、收入和奖励目标一起备份，包含进行中、已达成、未达成、已取消的记录及分配、转移数据。已删除的目标会被彻底移除，不再进入备份。

旧版本数据缺少新增设置时沿用默认值，未知扩展字段会被忽略；备份仍会检查完整性和账本数据。

偷闲用 AES-256-GCM 加密本地账本、设置、自定义背景和普通备份。密钥保存在这台 Mac 的钥匙串中。同一用户重装同一渠道的应用后，只要原数据目录和钥匙串仍在，就能自动读取。移动过目录时，可在「数据与备份」中选择原备份或包含 `settings.plist` 的文件夹。导出的 Excel 和图片不加密。

换 Mac 或从 TestFlight 改用 GitHub 版时，请在原应用仍能打开时，进入「数据与备份」，选择「导出迁移备份」，设置至少 12 个字符的密码。到新版本中选择「导入原始数据」，打开迁移备份并输入密码。迁移备份不依赖原钥匙串，密码遗失后无法找回。普通备份仍需原密钥。

<p align="center"><img src="docs/images/zh-CN/data-backup.webp" width="900" alt="导出与导入完整原始数据"></p>

### 6. 给赚回的时间设个奖励

在侧边栏打开「奖励目标」，点击「新建目标」，填写名称、奖励内容和金额，例如攒够 300 元买一件衣服，或攒够 200 元买一个游戏。可选择长期累计，或填写统计起止日期，并决定是否允许进度低于 0%。顶部工具栏可开启浮窗目标显示。

<p align="center"><img src="docs/images/zh-CN/reward-goals.webp" width="900" alt="奖励目标的多任务分配和正负进度，均为模拟数据"></p>

#### 6.1. 多个目标怎么分钱

可同时保留多个目标，按优先级或百分比分配。优先级模式先分配给排在上面的目标，拖动卡片的三横线可调整顺序；百分比模式在「分配方式」中统一调整正在进行的目标。比例以 1% 为步长，合计 100%；修改从保存当日起生效，已下班时可选择是否重新分配当天金额，历史日期不会被改写。

#### 6.2. 下班结算后检查是否达成

选择每天、每周或每月在下班结算时检查，累计进度不会随检查周期清零。未设置期限时会继续累计，到期未达标的目标列入「未达成」。达成后锁定结果，并可发送 macOS 通知、播放庆祝动画。进度上限为 100%，可选择允许负进度；目标存满后，后续金额会继续分配给其他目标。

#### 6.3. 转移金额和保留历史

通过顶部页签分别查看进行中、已达成、未达成和已取消的记录。在编辑目标时可从其他目标导入累计金额，也可在取消或删除时选择转出。可在符合条件的同币种目标之间转移正负累计金额，转入后立即检查是否达成；超出目标上限的转入会被拒绝。已达成可再挑战一次，未达成可延期或重新开始。

取消目标时，选择立即作废余额、转移至同期目标、七天后作废或一个月后作废。删除需确认，并彻底移除该目标及其历史记录。

## V. 外观与语言

### 1. 十二套风格

水墨、青花雅韵、浮世绘、动漫手绘、后印象、哥特彩窗、包豪斯、摩登装饰、西部牛仔、赛博都市、立体主义和波斯纹饰。每套风格统一配色、背景、控件造型与浮窗边饰。可交互预览控件和目标的不同状态，再选择应用；进度条、勾选反馈和庆祝动画随风格适配。调整窗口大小时，偷闲会复用清晰度足够的背景图，缩略图单独缓存。

在皮肤预览里选「顶部浮窗」，可以切换在岗状态。点底部的时钟即可加减示例工时。点「重新分配」，拖动分界点就能在两个状态之间分配工时。保存后，预览里的统计页会同步更新，实际记录保持不变。重新打开预览会恢复为 5 小时 20 分钟。

在皮肤预览中删除奖励目标，只会影响本次预览。重新打开预览，示例目标和记录就会恢复。赛博都市、水墨和哥特彩窗各有删除动画：赛博都市把卡片压成一道亮线，再从两端收束；水墨让文字和边框沿纸纹晕开，断墨后留白；哥特彩窗先裂出透光的细缝，再碎成玻璃片倾斜坠落。下方卡片随后平滑补位。打开 macOS 的「减弱动态效果」可跳过动画。

<p align="center"><img src="docs/images/zh-CN/style-gallery.webp" width="900" alt="语言与外观中的十二套皮肤选择页，原生界面截图"></p>

<table>
<tr><th>水墨</th><th>青花雅韵</th><th>浮世绘</th></tr>
<tr><td><img src="docs/images/zh-CN/style-ink-panel.webp" width="320" alt="水墨一级浮窗"></td><td><img src="docs/images/zh-CN/style-porcelain-panel.webp" width="320" alt="青花雅韵一级浮窗"></td><td><img src="docs/images/zh-CN/style-ukiyoe-panel.webp" width="320" alt="浮世绘一级浮窗"></td></tr>
<tr><th>动漫手绘</th><th>后印象</th><th>哥特彩窗</th></tr>
<tr><td><img src="docs/images/zh-CN/style-anime-panel.webp" width="320" alt="动漫手绘一级浮窗"></td><td><img src="docs/images/zh-CN/style-vanGogh-panel.webp" width="320" alt="后印象一级浮窗"></td><td><img src="docs/images/zh-CN/style-gothic-panel.webp" width="320" alt="哥特彩窗一级浮窗"></td></tr>
<tr><th width="33%">包豪斯</th><th width="33%">摩登装饰</th><th width="33%">西部牛仔</th></tr>
<tr><td><img src="docs/images/zh-CN/style-bauhaus-panel.webp" width="320" alt="包豪斯一级浮窗"></td><td><img src="docs/images/zh-CN/style-artDeco-panel.webp" width="320" alt="摩登装饰一级浮窗"></td><td><img src="docs/images/zh-CN/style-diner-panel.webp" width="320" alt="西部牛仔一级浮窗"></td></tr>
<tr><th>赛博都市</th><th>立体主义</th><th>波斯纹饰</th></tr>
<tr><td><img src="docs/images/zh-CN/style-cyberpunk-panel.webp" width="320" alt="赛博都市一级浮窗"></td><td><img src="docs/images/zh-CN/style-artNouveau-panel.webp" width="320" alt="立体主义一级浮窗"></td><td><img src="docs/images/zh-CN/style-persian-panel.webp" width="320" alt="波斯纹饰一级浮窗"></td></tr>
</table>

### 2. 自定义外观

风格预设统一管理颜色和背景；切回「自定义」后，恢复此前选择的颜色和图片。也可为菜单栏浮窗和设置窗口配置图片背景。

设置页面和页签会保留编辑内容与滚动位置，切换后可继续操作。

<p align="center"><img src="docs/images/zh-CN/appearance.webp" width="900" alt="外观设置中的风格选择与自定义选项"></p>

画作、纹样和素材的来源、授权依据及原件校验值详见 [NOTICE](NOTICE)。原创生成图片保留提示词与来源记录，遵循生成服务的适用条款，不冒充历史原作、电影画面或 CC0 素材。

### 3. 语言、币种与时区

设置页的标签保持等高，窗口较窄时，长标题会自动换行或缩小字号。支持英语、简体中文、繁体中文、日语、韩语、法语、德语和西班牙语。默认跟随系统语言，不支持时使用英语，也可以手动选择语言。重置显示设置时，确认窗口沿用当前皮肤和主题。点窗口外或按 Esc 可取消，确认重置后语言恢复为跟随系统。显示币种、工作时区可独立设置。切换薪酬地区会保留跟随系统或固定 UTC 偏移的选择。工作时区默认跟随系统，也可以选常用城市或手动设置。年终奖按月计算，单位「月」在英文界面显示为「mo」。

<p align="center"><img src="docs/images/zh-CN/time-zone-picker.webp" width="430" alt="选择常用城市或设置 UTC 时差"></p>

在「语言与设置 → 语言与外观」里可以看到当前版本。点击「检查更新」可打开 GitHub 最新发布页。

## VI. 隐私保护

在「语言与设置 → 隐私与验证」中，点击「薪资隐私保护」标题右侧的「隐私政策」即可查看全文。

### 1. 点一下就能藏住工资

隐藏工资等敏感金额，工时仍能照常看。

点浮窗底部的时钟可修正今日工时，可输入时分秒，或使用四档快捷调整（默认 −30、−1、+1、+30 min）。在「语言与设置 → 菜单栏 → 每次调整的工时」中，点击卡片中间的四个按钮即可修改对应的分钟数（1–1440 min），再点「保存配置」。悬停预览调整后的工时、工作价值和差额，点击调整，保存后生效。

在「语言与设置 → 菜单栏」选择累计工作价值或时间价值差额。累计值低于期望收入时为绿色，相等时为黑色，超过后为红色。差额正绿、零黑、负红。暂停计费和下班后可分别设置是否显示金额。锁定后沿用这两项设置，隐藏敏感信息或开启展示模式时不显示金额。

<p align="center"><img src="docs/images/zh-CN/menu-bar-settings.webp" width="790" alt="选择菜单栏金额内容及颜色"></p>

### 2. Option＋单击咖啡杯 随手锁住账本

单击菜单栏咖啡杯即可展开，默认按住 Option 单击锁定账本。可在「快捷键」中修改或关闭「锁定数据」预设，计时和防休眠照常用。

<p align="center"><img src="docs/images/zh-CN/shortcut-settings.webp" width="790" alt="自定义快捷键及锁定数据预设"></p>

| 隐藏敏感信息 | 锁定全部数据 |
| --- | --- |
| <img src="docs/images/zh-CN/sensitive-mask.webp" width="430" alt="隐藏敏感信息后金额显示为圆点"> | <img src="docs/images/zh-CN/locked.webp" width="430" alt="全局锁定后仅保留解锁与两个工作开关"> |

### 3. 想看时再解锁 看完随手收起来

Touch ID 或 Mac 登录密码保护个人薪资，解锁时长可自定，也可在本次运行中保持解锁直到手动锁定。配置和账本保存在本机。

## VII. 构建与许可

### 1. 自己构建

也可以直接下载 [macOS 安装包](https://github.com/Calcifer9420/DayPerk/releases/latest)。

需要 macOS 14.5 及以上，以及支持 Swift Testing 的 Xcode。

```bash
git clone https://github.com/Calcifer9420/DayPerk.git
cd DayPerk
xcodebuild -project DayPerk/DayPerk.xcodeproj -scheme DayPerk \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath build.noindex CODE_SIGNING_ALLOWED=NO build
```

产物是 `build.noindex/Build/Products/Release/DayPerk.app`。复制到“应用程序”后打开，点击菜单栏咖啡杯使用。

本地预览包使用独立的模拟数据，保留已有记录。正式包不会写入样例数据。

### 2. 使用与许可

薪酬和税额用于个人估算，实际发放与申报仍以工资条和税务记录为准。地区方案的适用范围可在应用内查看。

原创代码使用 [PolyForm Strict 1.0.0](LICENSE)，属于源码公开项目。允许按协议非商业使用，不授予商用、修改代码、衍生或再分发的权利；应用内配置可以自行调整。

第三方组件保留各自许可，详见 [NOTICE](NOTICE)。

### 3. 第三方版权声明

| 项目 | 版权归属 | 许可证 |
| --- | --- | --- |
| [Caffeine](https://github.com/domzilla/Caffeine) | © 2006–2018 Tomas Franzén / Lighthead Software · © 2018 Michael Jones / IntelliScape Computer Solutions · © 2022 Dominic Rodemer | [MIT](DayPerk/Sources/Resources/Caffeine-LICENSE.txt) |

第三方代码和数据来源的完整声明随应用分发，详见 [NOTICE](NOTICE)。
