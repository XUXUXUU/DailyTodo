import Foundation
var count = 0
func check(_ value: @autoclosure () -> Bool, _ name: String) { if !value() { fatalError("FAIL: \(name)") }; count += 1; print("PASS: \(name)") }
func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
let empty = Entry(day: "2026-10-29")
check(CopyFormatter.text(empty) == "• 今日任务：\n\n• 当前进度：\n\n• 卡点：", "空字段精确格式")
var filled = empty; filled.tasks = "\n  中文\n内部\n\n"; filled.progress = "80%"; filled.blockers = "等素材"
check(CopyFormatter.text(filled) == "• 今日任务：\n  中文\n内部\n\n• 当前进度：\n80%\n\n• 卡点：\n等素材", "中文多行顺序与空白行")
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: directory) }
let store = try Store(directory: directory)
var friday = try store.entry(day: "2026-10-23"); friday.tasks = "周五"; try store.save(friday)
var monday = try store.entry(day: "2026-10-26")
check(monday.tasks == "周五" && monday.inheritedFromDate == friday.day, "跨周末继承")
monday.tasks = "周一"; try store.save(monday)
let reopened = try store.entry(day: monday.day)
check(reopened.tasks == "周一", "当日幂等不覆盖")
check(store.entries.first(where: {$0.day == friday.day})?.tasks == "周五", "历史独立")
let restarted = try Store(directory: directory)
check(restarted.entries.count == 2, "重启落盘恢复")
try Data("broken".utf8).write(to: directory.appendingPathComponent("entries.json"))
let recovered = try Store(directory: directory)
check(recovered.warning != nil && !recovered.entries.isEmpty, "损坏恢复备份有提示")
try Data("bad".utf8).write(to: directory.appendingPathComponent("entries.bak"))
do { _ = try Store(directory: directory); fatalError("应拒绝损坏存储") } catch { count += 1; print("PASS: 双损坏停止覆盖") }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 0)!
check(ReminderRules.eligible(date("2026-10-26T08:50:00Z"), calendar: cal), "周一08:50")
check(!ReminderRules.eligible(date("2026-10-26T08:49:00Z"), calendar: cal), "提前不提醒")
check(!ReminderRules.eligible(date("2026-10-24T09:00:00Z"), calendar: cal), "周末不补弹")
check(!ReminderRules.eligible(date("2026-10-26T18:01:00Z"), calendar: cal), "晚间不补弹")
check(!ReminderRules.shouldPopup(date("2026-10-26T09:10:00Z"), lastDay: "2026-10-26", calendar: cal), "同日去重")
check(ReminderRules.validURL(URL(string:"dailytodo-reminder://open")!), "合法URL")
check(!ReminderRules.validURL(URL(string:"dailytodo-reminder://open?write=x")!), "拒绝URL参数")
print("\(count) tests passed")
let firstDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at:firstDirectory) }
let firstStore = try Store(directory:firstDirectory)
let first = try firstStore.entry(day:"2026-10-29")
check(first.tasks.isEmpty && first.progress.isEmpty && first.blockers.isEmpty, "首次空白记录")
var all = first; all.tasks = "任务"; all.progress = "进度"; all.blockers = "卡点"; try firstStore.save(all)
let restoredAll = try Store(directory:firstDirectory).entry(day:all.day)
check(restoredAll == all, "三栏及元数据完整重启恢复")
check(CopyFormatter.text(all) == "• 今日任务：\n任务\n\n• 当前进度：\n进度\n\n• 卡点：\n卡点", "完整精确正文无日期")
check(!ReminderRules.validURL(URL(string:"dailytodo-reminder://delete")!), "拒绝未知动作")
check(!ReminderRules.validURL(URL(string:"dailytodo-reminder://open/private")!), "拒绝URL路径")
check(!ReminderRules.shouldPopup(date("2026-10-26T09:10:00Z"),lastDay:"2026-10-23",calendar:cal), "v1.7禁止09:10补08:50提醒")
do { _ = try Store(directory:URL(fileURLWithPath:"/dev/null/unwritable")); fatalError("应报告目录不可写") } catch { count += 1; print("PASS: 无法创建目录明确失败") }
print("TOTAL: \(count) tests passed")
// v1.1: 配置、调度和兼容回归。改错默认值、漏传时间或旧时间残留均应使测试失败。
let migrated = try JSONDecoder().decode(ReminderConfiguration.self, from: Data("{\"reminderEnabled\":false}".utf8))
check(!migrated.reminderEnabled && migrated.time == ReminderTime(hour:8,minute:50), "旧配置迁移默认08:50且保留开关")
let time = ReminderTime(hour:9,minute:10)
let config = ReminderConfiguration(reminderEnabled:true,time:time)
let decodedConfig = try JSONDecoder().decode(ReminderConfiguration.self,from:JSONEncoder().encode(config))
check(decodedConfig == config, "自定义时间配置往返")
check(time.isValid && !ReminderTime(hour:24,minute:0).isValid && !ReminderTime(hour:9,minute:60).isValid, "小时分钟范围校验")
check(time.launchdIntervals.count == 5 && time.launchdIntervals.allSatisfy {$0["Hour"] == 9 && $0["Minute"] == 10}, "五个后台计划使用新时间")
check(time.notificationComponents.map {$0.weekday!} == [2,3,4,5,6] && time.notificationComponents.allSatisfy {$0.hour == 9 && $0.minute == 10}, "五个通知计划使用新时间")
check(!ReminderRules.eligible(date("2026-10-26T08:50:00Z"),time:time,calendar:cal), "09:10配置下旧08:50不触发")
check(ReminderRules.eligible(date("2026-10-26T09:10:00Z"),time:time,calendar:cal), "新09:10时间触发")
check(!ReminderRules.shouldPopup(date("2026-10-26T09:10:00Z"),lastDay:"2026-10-26",time:time,calendar:cal), "改时间不重复同日提醒")
check(ReminderRules.nextReminder(after:date("2026-10-23T10:00:00Z"),config:config,lastDay:nil,calendar:cal) == date("2026-10-26T09:10:00Z"), "下次提醒跨周末")
check(ReminderRules.nextReminder(after:date("2026-10-26T08:00:00Z"),config:config,lastDay:"2026-10-26",calendar:cal) == date("2026-10-27T09:10:00Z"), "当天已弹则下次为明天")
check(ReminderRules.nextReminder(after:date("2026-10-26T08:00:00Z"),config:migrated,lastDay:nil,calendar:cal) == nil, "关闭不计算提醒")
let late = ReminderTime(hour:23,minute:20)
check(ReminderRules.eligible(date("2026-10-26T23:20:00Z"),time:late,calendar:cal), "自定义晚间时间仍准时提醒")
check(!ReminderRules.eligible(date("2026-10-26T23:25:00Z"),time:late,calendar:cal), "晚间不补过期提醒")
print("V1.1 TOTAL: \(count) tests passed")
let legacyBytes = Data(#"{"schemaVersion":1,"entries":[{"id":"716A26A9-9902-4EBB-9115-5E265553BE63","day":"2026-10-23","tasks":"旧版任务","progress":"旧版进度","blockers":"旧版卡点","createdAt":814320000,"updatedAt":814320100}]}"#.utf8)
let legacyDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at:legacyDirectory,withIntermediateDirectories:true)
defer { try? FileManager.default.removeItem(at:legacyDirectory) }
try legacyBytes.write(to:legacyDirectory.appendingPathComponent("entries.json"))
let legacyStore = try Store(directory:legacyDirectory)
let inheritedLegacy = try legacyStore.entry(day:"2026-10-26")
check(inheritedLegacy.tasks == "旧版任务" && inheritedLegacy.progress == "旧版进度" && inheritedLegacy.blockers.isEmpty && inheritedLegacy.report?.videos.first?.work == "" && inheritedLegacy.report?.risks.first?.blocker == "", "旧记录跨日不带入工作内容和卡点")
check(legacyStore.entries.first(where:{$0.day == "2026-10-23"})?.id.uuidString == "716A26A9-9902-4EBB-9115-5E265553BE63", "迁移保留旧记录ID与历史")
let preservedDate = date("2026-10-26T23:00:00Z")
var shanghai = cal; shanghai.timeZone = TimeZone(identifier:"Asia/Shanghai")!
check(ReminderRules.nextReminder(after:preservedDate,config:config,lastDay:nil,calendar:shanghai) == date("2026-10-27T01:10:00Z"), "下次提醒按本地时区计算")
check(!CopyFormatter.text(Entry(day:"2026-10-29")).contains("交付节点") && !CopyFormatter.text(Entry(day:"2026-10-29")).contains("需要协调"), "占位提示不进入空白复制正文")
print("FINAL TOTAL: \(count) tests passed")
// v1.2
let messages = try CopyMessages.load(URL(fileURLWithPath:"Resources/CopyMessages.json"))
check(messages.count == 21 && Set(messages).count == 21, "仅21条已确认静态文案")
check(messages.first == "别忘了喝水，咖啡不算全部。" && messages.last == "希望今天的‘简单改一下’，真的很简单。", "文案首尾保持原文")
var picker = CopyMessages(messages:messages)
var lastMessage:String?
var noRepeat = true
for _ in 0..<1000 { let next = picker.next(); if next == lastMessage { noRepeat = false }; lastMessage = next }
check(noRepeat,"连续1000次随机无相邻重复")
let channels = ReminderConfiguration.load(UserDefaults(suiteName:"v12-empty-\(UUID().uuidString)")!)
check(channels.notificationsEnabled && channels.popupEnabled, "旧配置缺失渠道键默认兼容开启")
var independent = channels; independent.popupEnabled = false
check(independent.notificationsEnabled && !independent.effectivePopup && independent.effectiveNotifications, "关闭弹窗不影响通知渠道")
let cleanRoot=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let cleanData=cleanRoot.appendingPathComponent("Data"), backups=cleanRoot.appendingPathComponent("Backups")
defer { try? FileManager.default.removeItem(at:cleanRoot) }
let oldStore=try Store(directory:cleanData)
var old=Entry(day:"2026-10-23");old.tasks="仅用于隔离清理测试";try oldStore.save(old)
let archiveURL=try CleanReset.backupAndClear(directory:cleanData,backupRoot:backups,preferences:Data("preferences".utf8))
let cleanStore=try Store(directory:cleanData)
check(cleanStore.entries.isEmpty,"清理后真实历史为空")
let cleanRestart=try Store(directory:cleanData)
check(cleanRestart.entries.isEmpty,"重启仍为空，不恢复备份旧内容")
let backedStore=try Store(directory:archiveURL.appendingPathComponent("Data"))
check(backedStore.entries.first?.tasks == old.tasks,"清理前正文备份可恢复")
var fresh=try cleanStore.entry(day:"2026-10-29");fresh.tasks="清理后新任务";try cleanStore.save(fresh)
let reopenedNew=try Store(directory:cleanData)
check(reopenedNew.entries.count == 1 && reopenedNew.entries.first?.tasks == fresh.tasks,"清理后新记录可保存重启，不出现旧记录")
let inheritedNew=try reopenedNew.entry(day:"2026-10-30")
check(inheritedNew.tasks==fresh.tasks,"清理后新记录隔日继承")
print("V1.2 TOTAL: \(count) tests passed")
// v1.4 新用户识别与引导规则。
check(OnboardingPolicy.shouldPresent(preferences:[:],hasRecords:false),"真正全新用户显示引导")
check(!OnboardingPolicy.shouldPresent(preferences:[:],hasRecords:true),"有历史的老用户不强制引导")
check(!OnboardingPolicy.shouldPresent(preferences:["reminderHour":9,"reminderMinute":10],hasRecords:false),"旧提醒配置无损识别为存量用户")
check(!OnboardingPolicy.shouldPresent(preferences:["popupEnabled":false],hasRecords:false),"已有关闭偏好也算实际配置")
check(!OnboardingPolicy.shouldPresent(preferences:["onboardingSeen":true],hasRecords:false),"稍后/关闭后不反复弹引导")
check(OnboardingPolicy.presets.map(\.text)==["08:00","08:20","08:30","08:50"],"引导快捷项严格只有四个且不晚于08:50")
check(ReminderTime(hour:8,minute:53).isValid && ReminderTime(hour:9,minute:10).isValid,"引导任意分钟不受快捷项上限限制")
print("V1.4 TOTAL: \(count) tests passed")
var restartedMessages = CopyMessages(messages:messages,previous:messages[0])
check(restartedMessages.next() != messages[0],"重启恢复上一句后仍避免连续重复")
print("FINAL V1.4 TOTAL: \(count) tests passed")
var windowsLines=Entry(day:"2026-10-29");windowsLines.tasks="甲\r\n乙\r\n"
check(CopyFormatter.text(windowsLines)=="• 今日任务：\n甲\n乙\n\n• 当前进度：\n\n• 卡点：","CRLF多行粘贴不产生额外空行")
print("FINAL TOTAL: \(count) tests passed")
check(NotificationCopy.title == "该给瑶总发 Todo 啦！", "v1.5正式通知标题严格匹配")
check(NotificationCopy.testBody == "这是一条测试提醒", "测试通知正文严格匹配")
check(CopyFeedbackTiming.hold == 4.0 && CopyFeedbackTiming.dismissDelay(reduceMotion:false) >= 4.2, "入场动画之外完整保留4秒")
check(CopyFeedbackTiming.dismissDelay(reduceMotion:true) >= 4.12 && (0.35...0.45).contains(CopyFeedbackTiming.fade), "减少动态也保留4秒且平滑淡出")
print("V1.5 TOTAL: \(count) tests passed")

var versions16=DraftVersions();versions16.changed();let old16=versions16.current;versions16.changed();versions16.didSave(old16)
check(versions16.dirty,"旧保存确认不能标记新草稿已保存")
versions16.didSave(versions16.current);check(!versions16.dirty,"最新版本保存确认")
var numbering16=Entry(day:"2026-10-30");numbering16.tasks="1.甲\n2.乙"
check(CopyFormatter.text(numbering16).hasPrefix("• 今日任务：\n1.甲\n2.乙"),"圆点标题保留正文序号")
print("Core regression total: 65 tests passed")

var daily = Entry(day:"2026-12-01")
var report = ProductionReport()
check(report.isEmpty, "空模板不能触发飞书转发")
report.videos[0].name = "短片甲"
report.videos[0].work = "精剪"
report.videos[0].stage = "精剪中"
report.videos[0].halfUnits = 3
report.videos[0].reviewDay = "2026-12-02"
report.videos[0].period = "午休前"
report.videos.append(VideoWork(name:"短片乙",halfUnits:1,hours:true))
report.risks.append(WorkRisk(blocker:"缺镜头",coordination:"请摄影补拍",impact:"可能影响"))
daily.report = report
let output = CopyFormatter.text(daily)
check(output.contains("【短片甲】") && output.contains("【短片乙】") && !output.contains("视频名称") && !output.contains("视频 1"), "片名只出现为标题")
check(output.contains("1.5 天") && output.contains("0.5 小时") && output.contains("预计审核节点：12-02 午休前") && output.contains("日期：2026-12-01"), "半天、小时与时段")
check(!output.contains("当前卡点：无") && output.contains("当前卡点：缺镜头") && output.contains("请摄影补拍"), "多个风险与无卡点")
let reports = try Store(directory:directory.appendingPathComponent("reports"))
try reports.save(daily)
let updatedStore = try Store(directory:reports.directory)
check(updatedStore.entries.first(where:{$0.day == daily.day}) == daily,"新版多条记录落盘")
let tomorrow = try updatedStore.entry(day:"2026-12-02")
var expected = report
expected.videos[0].work = ""
expected.risks[1].blocker = ""
check(tomorrow.report == expected, "隔天仅清空工作和卡点，保留各项工时、进度、节点、协调及影响")
var edited = tomorrow
edited.report?.videos[1].setAmount(175)
edited.report?.videos[1].work = "补拍"
edited.report?.risks[0].blocker = "待确认"
try updatedStore.save(edited)
let reopenedReports = try Store(directory:reports.directory)
let sameDay = try reopenedReports.entry(day:edited.day)
check(sameDay == edited && reopenedReports.entries.contains(daily), "当天重开保留所有内容，昨日记录不变")
let following = try reopenedReports.entry(day:"2026-12-07")
expected.videos[1].setAmount(175)
check(following.report == expected, "跨周末多视频保留小数小时，所有卡点和工作重置")
print("Report tests passed")
var cleanReport = ProductionReport()
cleanReport.risks = [WorkRisk(blocker:" \n"),WorkRisk()]
check(cleanReport.text(day:"2026-12-01").hasSuffix("二、待协调事项及风险\n\n无卡点"),"多条空风险只输出一句无卡点")
cleanReport.risks[1].coordination = "确认片尾"
check(cleanReport.text(day:"2026-12-01").hasSuffix("需要协调的事项及人员：确认片尾"),"没有卡点也保留协调事项")
var manual = VideoWork()
check(VideoWork.parseAmount("1.25") == 125 && VideoWork.parseAmount("2.5") == 250 && VideoWork.parseAmount("-1") == nil,"手输与负数校验")
manual.setAmount(125)
manual.hours.toggle()
check(manual.duration == "1.25 小时","切换单位保留数值")
manual.setAmount(manual.amount+50)
check(manual.duration == "1.75 小时","滚轮增加半小时")
manual.setAmount(0)
check(manual.duration == "未填写","清空手动工时")
