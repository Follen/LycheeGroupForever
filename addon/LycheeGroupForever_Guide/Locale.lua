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
    doneTips = { "Tips: toggle the sidebar at bottom-left, drag bottom-right to resize, and click Guide at top-right anytime to replay.", "小贴士：左下角可收放侧边栏，拖动右下角可缩放窗口，点顶栏「引导」可随时重看。" },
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
    filterBody = { "Click Filters to narrow groups by role, level, or social.", "点「筛选」按职责、等级或好友过滤队伍。" },
    filterPickTitle = { "Try a Filter", "试选筛选条件" },
    filterPickBody = { "Click Healer inside the drawer to filter live.", "点一下「治疗」，实时过滤缺治疗的队伍。" },
    filterDoneTitle = { "Filtered Live", "已实时过滤" },
    filterDoneBody = { "The list narrowed to 3 healer-needed groups and the button shows the active count.", "列表已筛出 3 支缺治疗的队，顶部筛选按钮会显示已启用的条件数。" },

    applyToggleTitle = { "Lychee Groups Only", "筛选荔枝队" },
    applyToggleBody = { "Click Lychee only to show one-click apply groups.", "点「仅看荔枝队」，只看可一键申请的荔枝队。" },
    applyDoubleTitle = { "Double-Click to Apply", "双击一键申请" },
    applyDoubleBody = { "Double-click this Lychee group to open the apply dialog.", "双击高亮荔枝队，打开申请弹窗。" },
    applySubmitTitle = { "Send Demo Application", "提交模拟申请" },
    applySubmitBody = { "Click Apply to try it. Turning on Auto Apply skips this dialog later.", "点「申请」试试。以后开启「自动申请」双击可直接发送。" },
    applyTrackerTitle = { "Track & Cancel Anytime", "上方追踪与撤回" },
    applyTrackerBody = { "Your application appears here—click Cancel to withdraw, or enable Auto-accept for instant joins.", "申请已出现在上方申请栏，可点「取消」撤回；开「自动进组」后队长拉人自动进队。" },

    notesMarkTitle = { "Inspect & Rate Leaders", "看详情与记口碑" },
    notesMarkBody = { "Hover to read members and notes, then right-click this row and pick Recommend or Block.", "悬停可看成员与口碑标；右键高亮行，选「推荐」或「拉黑」试试实时标记。" },
    notesNavTitle = { "Open Player Notes", "查看荔枝笔记" },
    notesNavBody = { "Mark applied! Click Player Notes at the top to view the sandbox note list.", "标记已实时生效！点顶部「荔枝笔记」，看看记录汇总页。" },
    notesPreviewTitle = { "All Notes in One Place", "口碑集中管理" },
    notesPreviewBody = { "Sandbox records appear here. Search by first + surname, import/export, and get auto reminders on invite.", "所有标记都会汇总在这里（当前为沙盒数据），支持按名+姓检索、导入导出与受邀提醒。" },

    createNavTitle = { "Create a Group", "切到创建组队" },
    createNavBody = { "Click Create at the top to post your own listing.", "点顶部「创建组队」，试试自己发车招募。" },
    publishTitle = { "Post with Lychee Tag", "一键发车" },
    publishBody = { "Click Publish to post a demo listing with the Lychee tag and receive applicants.", "点「发布招募」体验沙盒发车，自动带荔枝标并接收申请。" },

    inviteTitle = { "Invite Applicants", "一键拉人" },
    inviteBody = { "Applicants appear live—click the green Invite button to bring them in.", "申请者已实时进入列表，点绿色勾选图标「邀请」一键拉人。" },
}

function private.Text(key, ...)
    local entry = strings[key]
    if not entry then return tostring(key) end
    local value = entry[A:GetLocale() == "enUS" and 1 or 2]
    if select("#", ...) > 0 then return value:format(...) end
    return value
end
