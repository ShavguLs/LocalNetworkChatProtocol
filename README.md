# Local Network Chat Protocol

This project implements a custom application-layer chat protocol for local network communication. It uses UDP broadcast for recipient discovery and TCP for the handshake and chat session.

## Requirements

- Lua 5.1
- LuaSocket

Check LuaSocket with:

```powershell
lua -e "local socket=require('socket'); print(socket._VERSION)"
```

## Project Files

- `protocol.lua` builds and parses protocol messages.
- `initiator.lua` starts discovery, accepts the TCP connection, validates the handshake, and starts the chat.
- `recipient.lua` listens for discovery messages, connects back to the initiator, sends the handshake, and starts the chat.
- `PROTOCOL_SPEC.md` explains the protocol design, message formats, workflow, error handling, and limitations.

## Demo Video

The project demonstration video is available at:

https://www.youtube.com/watch?v=gCxwuLZMO6k

The video shows the chat protocol running with two PowerShell windows, one for the recipient and one for the initiator.

## How to Run

Open two PowerShell windows in the project directory.

### 1. Start the Recipient

```powershell
lua recipient.lua nika
```

The argument `nika` is the recipient nickname.

### 2. Start the Initiator

```powershell
lua initiator.lua nika 5050 30
```

Arguments:

| Argument | Meaning |
|---|---|
| `nika` | Target recipient nickname |
| `5050` | TCP port used by the initiator |
| `30` | Discovery deadline in seconds |

## Chat Usage

After discovery and handshake are completed, the chat starts. The initiator sends the first message, then the recipient replies. The current implementation uses a simple turn-based message flow.

Type a normal message and press Enter to send it.

To close the chat, type:

```text
/quit
```

This sends a protocol close message:

```text
CLOSE reason=user_exit
```

For full details, see `PROTOCOL_SPEC.md`.

## Notes and Limitations

- Both applications should run on the same local network.
- UDP broadcast must be supported by the network.
- Firewall or antivirus software may block UDP or TCP traffic.
- The current chat flow is turn-based.
- The project does not include encryption or strong authentication.
- The current implementation is intended for one active chat session at a time.
