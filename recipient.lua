-- Recipient application for the local network chat protocol.
-- It listens for UDP discovery messages, connects back over TCP,
-- sends the handshake and joins the turn-based chat session

local socket = require("socket")
local protocol = require("protocol")

local DISCOVERY_PORT = 37020

local my_nickname = arg[1]

if my_nickname == nil then
    print("Usage: lua recipient.lua <nickname>")
    os.exit(1)
end

-- Runs the recipient side of the turn based chat after a successful handshake
local function run_chat(tcp)
    tcp:settimeout(nil)

    print("")
    print("Chat started")

    while true do
        local line, receive_err = tcp:receive("*l")

        if line == nil then
            print("Connection closed or failed: " .. tostring(receive_err))
            break
        end

        local message, parse_err = protocol.parse_message(line)

        if message == nil then
            print("Invalid message received: " .. tostring(parse_err))
        elseif message.type == "TEXT" then
            print("Peer: " .. tostring(message.fields.message))
        elseif message.type == "CLOSE" then
            print("Peer closed the connection: " .. tostring(message.fields.reason))
            break
        else
            print("Unexpected message type: " .. tostring(message.type))
        end

        io.write("You: ")
        local text = io.read("*l")

        if text == nil or text == "/quit" then
            local close_message = protocol.build_close("user_exit")
            tcp:send(close_message .. "\n")
            print("Connection close request sent")
            break
        end

        local text_message = protocol.build_text(text)
        tcp:send(text_message .. "\n")
    end
end

-- Listend for discovery messages broadcast by initiators on the local network
local udp = socket.udp()

udp:setsockname("*", DISCOVERY_PORT)
udp:settimeout(nil)

print("Recipient started")
print("Nickname: " .. my_nickname)
print("Listening for UDP discovery messages on port " .. DISCOVERY_PORT)

-- Keep listening because discovery messages may arrive at any time 
while true do
    local data, sender_ip, sender_port = udp:receivefrom()

    if data ~= nil then
        print("")
        print("Received UDP packet from " .. sender_ip .. ":" .. sender_port)
        print("Raw message: " .. data)

        local message, err = protocol.parse_message(data)

        if message == nil then
            print("Invlid protocol message: " .. err)
        elseif message.type ~= "DISCOVER" then
            print("Ignoring message type: " .. message.type)
        else
            local target_nickname = message.fields.nickname
            local deadline = message.fields.deadline
            local tcp_port = message.fields.port
            local uuid = message.fields.uuid

            print("Discovery message:")
            print("  nickname: " .. tostring(target_nickname))
            print("  deadline: " .. tostring(deadline))
            print("  tcp port: " .. tostring(tcp_port))
            print("  uuid: " .. tostring(uuid))

            if target_nickname == my_nickname then
                print("Connecting initiator at " .. sender_ip .. ":" .. tostring(tcp_port))

                local tcp = socket.tcp()
                tcp:settimeout(10)

                local ok, connect_err = tcp:connect(sender_ip, tonumber(tcp_port))

                if not ok then
                    print("TCP connection failed: " .. tostring(connect_err))
                    tcp:close()
                else
                    print("TCP connection established")

                    local handshake_message = protocol.build_handshake(uuid)
                    tcp:send(handshake_message .. "\n")

                    print("Sent handshake: " .. handshake_message)

                    local response_line, response_err = tcp:receive("*l")

                    if response_line == nil then
                        print("Failed to receive handshake resonse: " .. tostring(response_err))
                    else
                        print("Received handshake response: " .. response_line)

                        local response, parse_err = protocol.parse_message(response_line)

                        if response == nil then
                            print("Invalid handshake response: " .. tostring(parse_err))
                        elseif response.type ~= "HANDSHAKE_RESPONSE" then
                            print("Unexpected response type: " .. response.type)
                        elseif response.fields.status == "ACCEPTED" then
                            print("Handshake accepted from initiator")
                            run_chat(tcp)
                        else
                            print("Handshake rejected: " .. tostring(response.fields.reason))
                        end
                    end

                    tcp:close()
                end
            else
                print("Nickname does not match. Ignoring.")
            end
        end
    end
end
