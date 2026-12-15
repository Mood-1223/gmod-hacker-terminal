-- The bridge returns only bounded, content-addressed filenames, never Lua.
return function(item,loaded)
    local name,probe=item.name,item.probe
    if type(name)~="string" or not name:match("^%d+%-%x+%.dat$") or
        type(probe)~="string" or probe:find("..",1,true) then return false,"资源路径无效" end
    if not loaded[name] then
        local ok,mounted,files=pcall(game.MountGMA,"data/hacker/packages/"..name)
        if not ok or not mounted or type(files)~="table" or not next(files) then
            return false,"挂载失败，管理副本已保留，请重启后重试"
        end
        loaded[name]=true
    end
    if not file.Exists(probe,"GAME") or (probe:sub(-4)==".mdl" and not util.IsValidModel(probe)) then
        return false,"已挂载，但探测资源不可用 · "..probe
    end
    return true
end
