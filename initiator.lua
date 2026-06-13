-- Initiator application for the local network chat protocol.
-- It sends upd discovery, accepts a TCP connection, validates the handshake,
-- and starts chat session.

local socket = require("socket")
local protocol = require("protocol")

local DISCOVERY_PORT = 37020

local target_nickname = arg[1]
local tcp_port = tonumber(arg[2]) or 5050
local deadline_seconds = tonumber(arg[3]) or 30

if target_nickname == nil then
    print("Usage: lua initiator.lua <recipient_nickname> [tcp_port] [deadline_seconds]")
    os.exit(1)
end

-- This function generates uuid used to match discovery and handshake messages
local function generate_uuid()
    local template = "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx"

    return string.gsub(template, "[xy]", function(c)
        local v

        if c == "x" then
            v = math.random(0, 15)
        else
            v = math.random(8, 11)
        end

        return string.format("%x", v)
    end)
end


-- This function runs initiator side of chat after a successful handshake
local function run_chat(client)
    client:settimeout(nil)

    print("")
    print("Chat started. Type /quit to close the connection.")

    while true do
        io.write("You: ")
        local text = io.read("*l")

        if text == nil or text == "/quit" then
            local close_message = protocol.build_close("user_exit")
            client:send(close_message .. "\n")
            print("Connection close request sent")
            break
        end

        local text_message = protocol.build_text(text)
        client:send(text_message .. "\n")

        local line, receive_err = client:receive("*l")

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
    end
end

math.randomseed(os.time())

local uuid = generate_uuid()
local deadline = os.time() + deadline_seconds

-- Open tcp listener before sending discovery to the recipient can connect imediatelly
local tcp_server, tcp_err = socket.bind("*", tcp_port)

if tcp_server == nil then
    print("Failed to open TCP server: " .. tostring(tcp_err))
    os.exit(1)
end

tcp_server:settimeout(deadline_seconds)

local message = protocol.build_discover(
    target_nickname,
    deadline,
    tcp_port,
    uuid
)

local udp = socket.udp()

udp:setoption("broadcast", true)
udp:settimeout(1)

-- Broadcast the discovery request to reciepients on the local network 
local ok, err = udp:sendto(message, "255.255.255.255", DISCOVERY_PORT)

print("Initiator started")
print("Target nickname: " .. target_nickname)
print("TCP port: " .. tcp_port)
print("Deadline seconds: " .. deadline_seconds)
print("UUID: " .. uuid)
print("Discovery message: " .. message)

if ok then
    print("UDP discovery broadcast sent to port " .. DISCOVERY_PORT)
else
    print("Failed to send UDP broadcast: " .. tostring(err))
    udp:close()
    tcp_server:close()
    os.exit(1)
end

udp:close()

print("Waiting for TCP connection...")

local client, accept_err = tcp_server:accept()

if client == nil then
    print("No TCP connection received: " .. tostring(accept_err))
    tcp_server:close()
    os.exit(1)
end

client:settimeout(10)

print("TCP connection accepted")

local line, receive_err = client:receive("*l")

if line == nil then
    print("Failed to receive handshake: " .. tostring(receive_err))
    client:close()
    tcp_server:close()
    os.exit(1)
end

print("Received TCP message: " .. line)

-- Validate that the tcp handshake matches the active discovery request 
local handshake, parse_err = protocol.parse_message(line)

if handshake == nil then
    local response = protocol.build_handshake_response("REJECTED", parse_err)
    client:send(response .. "\n")
    print("Rejected handshake: " .. parse_err)
elseif handshake.type ~= "HANDSHAKE" then
    local response = protocol.build_handshake_response("REJECTED", "expected_handshake")
    client:send(response .. "\n")
    print("Rejected handshake: expected HANDSHAKE")
elseif handshake.fields.uuid ~= uuid then
    local response = protocol.build_handshake_response("REJECTED", "invalid_uuid")
    client:send(response .. "\n")
    print("Rejected handshake: invalid UUID")
elseif os.time() > deadline then
    local response = protocol.build_handshake_response("REJECTED", "deadline_expired")
    client:send(response .. "\n")
    print("Rejected handshake: deadline expired")
else
    local response = protocol.build_handshake_response("ACCEPTED")
    client:send(response .. "\n")
    print("Handshake accepted")
    run_chat(client)
end

client:close()
tcp_server:close()
