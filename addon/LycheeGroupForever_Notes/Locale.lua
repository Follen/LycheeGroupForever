local _, private = ...
local A = _G.LycheeGroupForever

local strings = {
    title = { "Player Notes", "玩家记录", "玩家紀錄" },
    player = { "Player", "玩家", "玩家" },
    note = { "Note", "备注", "備註" },
    tags = { "Tags", "标签", "標籤" },
    rating = { "Rating", "评价", "評價" },
    none = { "No rating", "未评价", "未評價" },
    recommended = { "Recommended", "推荐", "推薦" },
    blocked = { "Blocked", "已屏蔽", "已封鎖" },
    add = { "Add note", "添加记录", "新增紀錄" },
    edit = { "Edit note", "编辑记录", "編輯紀錄" },
    remove = { "Remove note", "删除记录", "刪除紀錄" },
    empty = { "No player notes yet", "暂无玩家记录", "暫無玩家紀錄" },
    noNote = { "No note text", "未填写备注", "未填寫備註" },
    rosterHit = { "%s joined your group [%s] — %s", "%s 加入了队伍［%s］：%s", "%s 加入了隊伍［%s］：%s" },
    inviteReceived = { "%s invited you to a group [%s] — %s", "%s 邀请你组队［%s］：%s", "%s 邀請你組隊［%s］：%s" },
    import = { "Import notes", "导入记录", "匯入紀錄" },
    export = { "Export notes", "导出记录", "匯出紀錄" },
    merge = { "Merge", "合并", "合併" },
    replace = { "Replace all", "替换全部", "取代全部" },
    invalidFormat = { "This text is not a valid player notes export.", "这段文本不是有效的玩家记录导出。", "這段文字不是有效的玩家紀錄匯出。" },
    invalidMode = { "Choose whether to merge or replace the notes.", "请选择合并或替换记录。", "請選擇合併或取代紀錄。" },
    exportFailed = { "Could not export player notes.", "无法导出玩家记录。", "無法匯出玩家紀錄。" },
    badIdentity = { "Enter a valid player name.", "请输入有效的玩家姓名。", "請輸入有效的玩家姓名。" },
    invalidRecord = { "The player note contains invalid data.", "玩家记录含有无效数据。", "玩家紀錄含有無效資料。" },
    duplicateGUID = { "This character already has a note under another name.", "此角色已用另一个姓名建立记录。", "此角色已用另一個姓名建立紀錄。" },
    badStorage = { "Could not read the player notes database.", "无法读取玩家记录存档。", "無法讀取玩家紀錄存檔。" },
}

local indexes = { enUS = 1, zhCN = 2, zhTW = 3 }

function private.Text(key, ...)
    local entry = strings[key]
    local text = entry and entry[indexes[A:GetLocale()] or 1] or key
    if select("#", ...) > 0 then return text:format(...) end
    return text
end
