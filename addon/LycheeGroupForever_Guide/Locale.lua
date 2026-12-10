local addonName, private = ...
local A = _G.LycheeGroupForever

local strings = {
    welcomeTitle = { "Lychee LFG Quick Tour", "荔枝组队 · 快速上手" },
    welcomeBody = { "6-step safe sandbox tour—try real controls without touching your data.", "6 步安全沙盒体验，放心点按真实控件，不影响真实数据。" },
    start = { "Start Tour", "开始体验" },
    skip = { "Skip", "跳过" },
    skipStep = { "Skip step", "跳过此步" },
    prev = { "Back", "上一步" },
    next = { "Next", "下一步" },
    finish = { "Done", "完成" },
    doneTitle = { "You're All Set", "上手完成" },
    doneBody = { "Switched back to your live data. You can find groups or post listings right away.", "已切回真实数据，现在可以直接寻队或发车。" },
    doneTips = { "Tips: right-click any group to block its leader (manage in Settings → Blocked Leaders), toggle the sidebar at bottom-left, or click Guide anytime to replay.", "小贴士：右键队伍可屏蔽队长（在「设置 → 屏蔽列表」管理），左下角可收放侧边栏，点顶栏「引导」可随时重看。" },
    doneStart = { "Start Using", "开始使用" },
    counter = { "%d / %d", "%d / %d" },
    combat = { "Start the guide after combat ends.", "请在战斗结束后开始引导。" },
    unavailable = { "Could not open the guide window.", "无法打开引导窗口。" },
    demoBanner = { "Sandbox", "演示模式" },

    searchTitle = { "Pick a Category", "选活动分类" },
    searchBody = { "Click Dungeons on the left to open the activity picker.", "点左侧「地下城」打开副本选择器。" },
    searchRowTitle = { "Select a Dungeon", "勾选副本" },
    searchRowBody = { "Click the highlighted dungeon to select it.", "点一下高亮副本将其勾选。" },
    searchConfirmTitle = { "Start Search", "开始搜索" },
    searchConfirmBody = { "Click Search to view matching groups.", "点「搜索」查看匹配队伍。" },

    filterTitle = { "Open Filters", "打开筛选" },
    filterBody = { "Click Filters to narrow groups by role, level, class, or social; use the top-right pill to quickly filter solo listings.", "点「筛选」按职责、等级、职业或社交关系过滤；列表右上角还可一键切换单人队筛选。" },
    filterPickTitle = { "Try a Filter", "试选筛选条件" },
    filterPickBody = { "Click Healer inside the drawer to filter live.", "点一下「治疗」，实时过滤缺治疗的队伍。" },
    filterDoneTitle = { "Filtered Live", "已实时过滤" },
    filterDoneBody = { "The list narrowed to 3 healer-needed groups and the button shows the active count.", "列表已筛出 3 支缺治疗的队，顶部筛选按钮会显示已启用的条件数。" },

    applyToggleTitle = { "Lychee Groups Only", "筛选荔枝队" },
    applyToggleBody = { "Click Lychee only to show one-click apply groups.", "点「仅看荔枝队」，只看可一键申请的荔枝队。" },
    applyDoubleTitle = { "Double-Click to Apply", "双击一键申请" },
    applyDoubleBody = { "Double-click this Lychee group to open the apply dialog.", "双击高亮荔枝队，打开申请弹窗。" },
    applySubmitTitle = { "Send Demo Application", "提交模拟申请" },
    applySubmitBody = { "Click Apply to try it. With Auto Apply on, double-clicking a Lychee group applies immediately, and a regular group whispers your note directly.", "点「申请」试试。开启「自动申请」后，双击荔枝队直接申请，双击普通队若填了备注也会直接密语。" },
    applyTrackerTitle = { "Track & Cancel Anytime", "上方追踪与撤回" },
    applyTrackerBody = { "Your application appears here—click Cancel to withdraw, or enable Auto-accept for instant joins.", "申请已出现在上方申请栏，可点「取消」撤回；开「自动进组」后队长拉人自动进队。" },

    notesMarkTitle = { "Inspect & Add Notes", "看详情与记笔记" },
    notesMarkBody = { "Hover to inspect members and notes, then right-click this row to open Lychee Notes (or Block leader).", "悬停可看成员与笔记；右键高亮行点「编辑 · 荔枝笔记」即可记录备注，右键也可「屏蔽队长」。" },
    notesNavTitle = { "Open Lychee Notes", "查看荔枝笔记" },
    notesNavBody = { "Click Lychee Notes at the top to view and manage your sandbox note list.", "点顶部「荔枝笔记」，看看笔记汇总页。" },
    notesPreviewTitle = { "All Notes in One Place", "笔记集中管理" },
    notesPreviewBody = { "Sandbox notes appear here. Search by first + surname and get automatic Lychee Note reminders on invite or party join.", "所有笔记都会汇总在这里（当前为沙盒数据），支持按名+姓检索，受邀或入队时自动聊天提醒。" },

    createNavTitle = { "Create a Group", "切到创建组队" },
    createNavBody = { "Click Create at the top to post your own listing.", "点顶部「创建组队」，试试自己发车招募。" },
    publishTitle = { "Choose Role & Post", "选职责并一键发车" },
    publishBody = { "Pick your role on the right and select one or more activities, then click the bottom-right button to post a demo Lychee listing.", "右侧可随时切换「我的职责」，活动支持同分类多选；点右下角按钮体验沙盒发车，自动带荔枝标并接收申请。" },

    inviteTitle = { "Invite Applicants", "一键拉人" },
    inviteBody = { "Applicants appear live (noted players show a neutral Note tag)—click the green Invite button to bring them in, or switch to Whispers.", "申请者已实时进入列表（有荔枝笔记会显示「笔记」标签），点绿色勾选图标「邀请」一键拉人，也可切「密语消息」处理私聊。" },
}

function private.Text(key, ...)
    local entry = strings[key]
    if not entry then return tostring(key) end
    local value = entry[A:GetLocale() == "enUS" and 1 or 2]
    if select("#", ...) > 0 then return value:format(...) end
    return value
end
