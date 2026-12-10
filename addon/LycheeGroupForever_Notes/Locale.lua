local _, private = ...
local A = _G.LycheeGroupForever

local strings = {
    title = { "Lychee Notes", "荔枝笔记", "荔枝筆記" },
    player = { "Player", "玩家", "玩家" },
    note = { "Note", "备注", "備註" },
    noteTag = { "Note", "笔记", "筆記" },
    tags = { "Tags", "标签", "標籤" },
    add = { "Add note", "添加笔记", "新增筆記" },
    edit = { "Edit note", "编辑笔记", "編輯筆記" },
    remove = { "Remove note", "删除笔记", "刪除筆記" },
    empty = { "No notes yet", "暂无荔枝笔记", "暫無荔枝筆記" },
    noNote = { "No note text", "未填写备注", "未填寫備註" },
    rosterHit = { "%s joined your group [Lychee Note] — %s", "%s 加入了队伍［荔枝笔记］：%s", "%s 加入了隊伍［荔枝筆記］：%s" },
    inviteReceived = { "%s invited you to a group [Lychee Note] — %s", "%s 邀请你组队［荔枝笔记］：%s", "%s 邀請你組隊［荔枝筆記］：%s" },
    badIdentity = { "Enter a valid player name.", "请输入有效的玩家姓名。", "請輸入有效的玩家姓名。" },
    invalidRecord = { "The player note contains invalid data.", "玩家笔记含有无效数据。", "玩家筆記含有無效資料。" },
    duplicateGUID = { "This character already has a note under another name.", "此角色已用另一个姓名建立笔记。", "此角色已用另一個姓名建立筆記。" },
    badStorage = { "Could not read the player notes database.", "无法读取荔枝笔记存档。", "無法讀取荔枝筆記存檔。" },
}

local indexes = { enUS = 1, zhCN = 2, zhTW = 3 }

function private.Text(key, ...)
    local entry = strings[key]
    local text = entry and entry[indexes[A:GetLocale()] or 1] or key
    if select("#", ...) > 0 then return text:format(...) end
    return text
end
