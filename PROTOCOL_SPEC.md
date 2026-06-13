# Local Network Chat Protocol Specification

## 1. Project Overview

This project defines and implements a custom application-layer protocol for a local network chat system. The protocol allows one user to discover another user on the same local network, request a connection, complete a handshake, exchange text messages, and close the connection in an organized way.

The system uses two different transport protocols. UDP broadcast is used for discovery because the initiator does not know the recipient's exact address in advance. TCP is used after discovery because chat messages and handshake messages require reliable delivery and ordered communication.

The protocol is implemented using two applications:

- `initiator.lua` starts the discovery process, listens for a TCP connection, validates the handshake, and begins the chat.
- `recipient.lua` listens for UDP discovery messages, checks whether the requested nickname matches its own nickname, connects back to the initiator over TCP, and participates in the chat.

## 2. Design Goals

The protocol was designed with the following goals:

- Simplicity: messages use a readable text-based format.
- Debuggability: protocol messages can be printed and inspected directly during testing.
- Reliability after discovery: TCP is used for the handshake and chat phase.
- Request validation: a UUID is used to match a TCP handshake with a previous UDP discovery request.
- Expiration control: each discovery request includes a deadline.
- Clear termination: the protocol defines a close message instead of ending the connection silently.

This design keeps the protocol easy to understand while still demonstrating the main concepts of application-layer protocol design.

## 3. Transport Usage

The protocol uses UDP and TCP for different purposes.

### 3.1 UDP Discovery

UDP broadcast is used only for the discovery phase. The initiator sends a `DISCOVER` message to the local network broadcast address. Any recipient application on the same local network can receive this message.

The discovery UDP port is:

```text
37020
```

The UDP discovery message contains the target nickname, the initiator's TCP port, a deadline, and a UUID.

### 3.2 TCP Communication

TCP is used after the recipient receives a valid discovery message for its nickname. The recipient connects back to the initiator using the IP address from the UDP packet and the TCP port included in the `DISCOVER` message.

TCP is used for:

- handshake request
- handshake response
- text message exchange
- connection close request

TCP is chosen for these parts because it provides reliable and ordered delivery.

## 4. Message Format

The protocol uses a simple text-based message format. Each message starts with a message type, followed by optional key-value fields.

General format:

```text
TYPE key=value;key=value
```

Examples:

```text
DISCOVER nickname=nika;deadline=1781311450;port=5050;uuid=260e0f72-75c4-4b97-a2d0-d0d2c6670401
HANDSHAKE uuid=260e0f72-75c4-4b97-a2d0-d0d2c6670401
HANDSHAKE_RESPONSE status=ACCEPTED
TEXT message=hello
CLOSE reason=user_exit
```

The message type identifies the purpose of the message. Field names and field values are separated by `=`. Multiple fields are separated by `;`.

When messages are sent over TCP, each protocol message is terminated by a newline character. This allows the receiver to read one complete message at a time.

UDP discovery messages are sent as a single UDP datagram.

## 5. Escaping Rules

Some characters have special meaning in the protocol format. For example, `;` separates fields and `=` separates field names from field values. To allow these characters inside field values, the protocol uses escaping.

The following escaping rules are used:

| Original Character | Encoded Form |
|---|---|
| `%` | `%25` |
| `;` | `%3B` |
| `=` | `%3D` |
| newline `\n` | `%0A` |
| carriage return `\r` | `%0D` |

Escaping is applied to field values before sending a message. The receiver reverses the escaping process when parsing the message.

Example original text:

```text
hello; a=b
```

Encoded field value:

```text
hello%3B a%3Db
```

Complete protocol message:

```text
TEXT message=hello%3B a%3Db
```

After parsing, the receiver reads the message value as:

```text
hello; a=b
```

## 6. Message Types

This section defines all message types used by the protocol.

### 6.1 DISCOVER

The `DISCOVER` message is sent by the initiator using UDP broadcast. It is used to find a specific recipient by nickname.

Format:

```text
DISCOVER nickname=<nickname>;deadline=<unix_time>;port=<tcp_port>;uuid=<request_uuid>
```

Fields:

| Field | Required | Meaning |
|---|---|---|
| `nickname` | Yes | Nickname of the intended recipient |
| `deadline` | Yes | Unix timestamp after which the request is expired |
| `port` | Yes | TCP port where the initiator is listening |
| `uuid` | Yes | Random unique identifier for this discovery request |

Example:

```text
DISCOVER nickname=nika;deadline=1781311450;port=5050;uuid=260e0f72-75c4-4b97-a2d0-d0d2c6670401
```

### 6.2 HANDSHAKE

The `HANDSHAKE` message is sent by the recipient over TCP after connecting to the initiator. It proves that the recipient is responding to a specific discovery request.

Format:

```text
HANDSHAKE uuid=<request_uuid>
```

Fields:

| Field | Required | Meaning |
|---|---|---|
| `uuid` | Yes | UUID copied from the `DISCOVER` message |

Example:

```text
HANDSHAKE uuid=260e0f72-75c4-4b97-a2d0-d0d2c6670401
```

### 6.3 HANDSHAKE_RESPONSE

The `HANDSHAKE_RESPONSE` message is sent by the initiator over TCP after it validates the recipient's handshake.

Accepted format:

```text
HANDSHAKE_RESPONSE status=ACCEPTED
```

Rejected format:

```text
HANDSHAKE_RESPONSE status=REJECTED;reason=<reason>
```

Fields:

| Field | Required | Meaning |
|---|---|---|
| `status` | Yes | `ACCEPTED` or `REJECTED` |
| `reason` | Only for rejection | Reason why the handshake was rejected |

Possible rejection reasons:

- `invalid_uuid`
- `deadline_expired`
- `expected_handshake`
- `invalid_format`

Example:

```text
HANDSHAKE_RESPONSE status=ACCEPTED
```

### 6.4 TEXT

The `TEXT` message is used after a successful handshake to exchange chat messages over TCP.

Format:

```text
TEXT message=<escaped_text>
```

Fields:

| Field | Required | Meaning |
|---|---|---|
| `message` | Yes | Text content of the chat message |

Example:

```text
TEXT message=hello
```

Example with escaped characters:

```text
TEXT message=hello%3B a%3Db
```

### 6.5 CLOSE

The `CLOSE` message is sent when one side wants to end the chat session in an organized way.

Format:

```text
CLOSE reason=<reason>
```

Fields:

| Field | Required | Meaning |
|---|---|---|
| `reason` | Yes | Reason for closing the connection |

Example:

```text
CLOSE reason=user_exit
```

### 6.6 ERROR

The `ERROR` message is an optional protocol message that can be used to report protocol-level errors.

Format:

```text
ERROR reason=<reason>
```

Fields:

| Field | Required | Meaning |
|---|---|---|
| `reason` | Yes | Description or code for the error |

Example:

```text
ERROR reason=invalid_format
```

## 7. Normal Communication Workflow

The normal communication flow is:

1. The initiator opens a TCP listener on the selected TCP port.
2. The initiator sends a UDP `DISCOVER` message to the local network broadcast address.
3. The recipient receives the UDP discovery message.
4. The recipient checks whether the `nickname` field matches its own nickname.
5. If the nickname matches, the recipient opens a TCP connection to the initiator.
6. The recipient sends a `HANDSHAKE` message containing the UUID from the discovery message.
7. The initiator validates the UUID and checks that the deadline has not expired.
8. The initiator sends a `HANDSHAKE_RESPONSE` message.
9. If the handshake is accepted, both applications enter the chat state.
10. Text messages are exchanged using `TEXT` messages.
11. Either side can send a `CLOSE` message to end the session.

Workflow diagram:

```text
Initiator                                Recipient
    |                                        |
    | --- UDP DISCOVER -------------------> |
    |                                        |
    | <--------- TCP CONNECT --------------- |
    |                                        |
    | <--------- HANDSHAKE ----------------- |
    |                                        |
    | --- HANDSHAKE_RESPONSE ACCEPTED ----> |
    |                                        |
    | <---------- TCP TEXT ----------------> |
    |                                        |
    | <---------- TCP CLOSE --------------- |
```

## 8. State Transitions

### 8.1 Initiator States

The initiator follows these states:

```text
IDLE -> TCP_LISTENING -> DISCOVERY_SENT -> HANDSHAKE_WAIT -> CHATTING -> CLOSED
```

State meanings:

| State | Meaning |
|---|---|
| `IDLE` | Program has started but no request has been sent |
| `TCP_LISTENING` | TCP server socket is open and waiting for a connection |
| `DISCOVERY_SENT` | UDP discovery message has been broadcast |
| `HANDSHAKE_WAIT` | TCP connection is accepted and initiator waits for handshake |
| `CHATTING` | Handshake is accepted and text messages can be exchanged |
| `CLOSED` | Chat session is closed |

### 8.2 Recipient States

The recipient follows these states:

```text
LISTENING -> DISCOVERY_RECEIVED -> TCP_CONNECTING -> HANDSHAKE_SENT -> CHATTING -> CLOSED
```

State meanings:

| State | Meaning |
|---|---|
| `LISTENING` | Recipient is waiting for UDP discovery messages |
| `DISCOVERY_RECEIVED` | Recipient has received a discovery message for its nickname |
| `TCP_CONNECTING` | Recipient is connecting to the initiator over TCP |
| `HANDSHAKE_SENT` | Recipient has sent the handshake message |
| `CHATTING` | Handshake is accepted and text messages can be exchanged |
| `CLOSED` | Chat session is closed |

## 9. Error Handling

The protocol handles expected error cases as follows:

| Error Case | Behavior |
|---|---|
| Recipient nickname does not match | Recipient ignores the discovery message |
| Invalid message format | Message is rejected or ignored and an error is printed |
| TCP connection fails | Recipient prints an error and returns to listening |
| UUID does not match | Initiator sends `HANDSHAKE_RESPONSE status=REJECTED;reason=invalid_uuid` |
| Deadline has expired | Initiator sends `HANDSHAKE_RESPONSE status=REJECTED;reason=deadline_expired` |
| Expected handshake is not received | Initiator sends `HANDSHAKE_RESPONSE status=REJECTED;reason=expected_handshake` |
| Connection closes unexpectedly | Application prints an error and closes the current session |
| User types `/quit` | Application sends `CLOSE reason=user_exit` |

## 10. Assumptions and Limitations

The protocol is designed for local network use. It assumes that UDP broadcast is supported by the network and that firewalls allow the required UDP and TCP traffic.

Known limitations:

- The protocol does not work across different networks without routing, VPN, or port forwarding.
- UDP broadcast delivery is not guaranteed.
- The current implementation supports a simple turn-based chat flow.
- The current implementation is intended for one active chat session at a time.
- The protocol does not provide encryption.
- The protocol does not provide strong authentication.
- Firewalls or antivirus software may block UDP discovery or TCP connections.

## 11. Implementation Notes

The implementation is written in Lua using LuaSocket.

Main files:

- `protocol.lua` builds and parses protocol messages.
- `initiator.lua` sends discovery, accepts TCP connections, validates handshakes, and starts chat.
- `recipient.lua` listens for discovery, connects back to the initiator, sends the handshake, and starts chat.

The implementation uses newline-delimited messages over TCP. This means each sent TCP message ends with `\n`, and each receiver reads one line at a time.
