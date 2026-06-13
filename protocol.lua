-- Shared protocol module for building and parsing chat protocol messages;
-- The protocol uses text messages in the format: TYPE key=value; key=value

local protocol = {}

-- escapes reserved protocol characters inside field values 
function protocol.escape(value)
    value = tostring(value)
    value = string.gsub(value, "%%", "%%25")
    value = string.gsub(value, ";", "%%3B")
    value = string.gsub(value, "=", "%%3D")
    value = string.gsub(value, "\n", "%%0A")
    value = string.gsub(value, "\r", "%%0D")
    
    return value
end

-- Converts escaped protocol sequences back to their original characters
function protocol.unescape(value)
    value = tostring(value)

    local function replace_escape(code)
        if code == "25" then
            return "%"
        elseif code == "3B" then
            return ";"
        elseif code == "3D" then
            return "="
        elseif code == "0A" then
            return "\n"
        elseif code == "0D" then
            return "\r"
        end

        error("invalid_escape")
    end

    local ok, result = pcall(function()
        return string.gsub(value, "%%(%x%x)", replace_escape)
    end)

    if not ok then 
        return nil, "invalid_escape"
    end

    if string.find(result, "%%") then
        return nil, "invalid_escape"
    end

    return result
end

-- Builds a ptorocol line from a message type and key value fields
local function build_message(message_type, fields)
    local parts = {}

    for key, value in pairs(fields) do
        table.insert(parts, key .. "=" .. protocol.escape(value))
    end

    if #parts == 0 then
        return message_type
    end

    return message_type .. " " .. table.concat(parts, ";")
end

-- Message builders for each protocol message type
function protocol.build_discover(nickname, deadline, port, uuid)
    return build_message("DISCOVER", {
        nickname = nickname,
        deadline = deadline,
        port = port,
        uuid = uuid
    })
end

function protocol.build_handshake(uuid)
    return build_message("HANDSHAKE", {
        uuid = uuid
    })
end

function protocol.build_handshake_response(status, reason)
    local fields = {
        status = status
    }

    if reason ~= nil then
        fields.reason = reason
    end

    return build_message("HANDSHAKE_RESPONSE", fields)
end

function protocol.build_text(message)
    return build_message("TEXT", {
        message = message
    })
end

function protocol.build_close(reason)
    return build_message("CLOSE", {
        reason = reason
    })
end

function protocol.build_error(reason)
    return build_message("ERROR", {
        reason = reason
    })
end

-- Parses one protocol message line into a message type and a fiends table 
function protocol.parse_message(line)
    if line == nil or line == "" then
        return nil, "empty_message"
    end

    local message_type, rest = string.match(line, "^(%S+)%s*(.*)$")

    if message_type == nil or message_type == "" then
        return nil, "invalid_format"
    end


    local fields = {}

    if rest ~= nil and rest ~= "" then
        for part in string.gmatch(rest, "([^;]+)") do
            local key, value = string.match(part, "^(%S+)=(.*)$")

            if key == nil or key == "" then
                return nil, "invalid_field"
            end

            local decoded_value, err = protocol.unescape(value)

            if decoded_value == nil then
                return nil, err
            end

            fields[key] = decoded_value
        end
    end

    return {
        type = message_type,
        fields = fields
    }
end

return protocol

