return function(eq, fixture)
    local env, _, group = fixture()
    setfenv(assert(loadfile("addon/LycheeGroupForever_Group/Domain/WhisperTemplates.lua")), env)("Group", group)
    local T = group.WhisperTemplates
    eq(T.Render(T.Compile("{活动}{职责}{信息}{装等}{职责}"), "A", "奶", "60", "58"), "A奶6058奶")
    eq(T.TruncateUTF8(string.rep("a", 253) .. "奶", 255), string.rep("a", 253))
    eq(#T.Render(T.Compile(string.rep("奶", 100))), 255)
    eq(T.Render(T.Compile("[荔枝组队] 你好")), "你好")
end
