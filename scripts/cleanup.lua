-- Redis清理脚本
-- 删除匹配模式的所有键

local pattern = ARGV[1]
local cursor = "0"
local deleted = 0

repeat
    local result = redis.call("SCAN", cursor, "MATCH", pattern, "COUNT", 1000)
    cursor = result[1]
    local keys = result[2]
    
    if #keys > 0 then
        deleted = deleted + redis.call("DEL", unpack(keys))
    end
until cursor == "0"

return deleted