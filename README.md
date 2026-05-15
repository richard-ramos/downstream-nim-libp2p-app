# Downstream nim-libp2p app

Small downstream app that demonstrates a service building an advertised
capability record from the switch protocol set during `Service.setup()`, before
an application protocol is mounted.

The point is the lifecycle ordering. A downstream service can reasonably use
`Service.setup()` to read from `Switch` and build a node/capability record, such
as an ENR-like advertised record. However, `SwitchBuilder.build()` calls service
setup before returning the switch, and downstream code can still mount
application protocols before `switch.start()`.

That means the record built in `setup()` can be stale before the switch even
starts.

## Install

```sh
nimble install git@github.com:richard-ramos/downstream-nim-libp2p-app.git
```

This builds and installs the `protocol_registry_service` binary.

## Run

```sh
protocol_registry_service
```

Example output:

```text
Capability record built during Service.setup():
  peerId: 12D3KooWFQtijn8frqY8FqwgaaTnVUF8YNWMsVxMnbZ58wgaWkkW
  protocols:
  <none>

App mounted Waku Light Push before switch.start(): /vac/waku/lightpush/2.0.0-beta1
Actual switch protocols before switch.start():
  /ipfs/id/1.0.0
  /ipfs/id/push/1.0.0
  /vac/waku/lightpush/2.0.0-beta1

Waku Light Push present in advertised record: false
Waku Light Push present before start: true

Discovery impact:
  Other peers reading the advertised record would not learn that this node supports Waku Light Push.
  The local switch does support it before start, but the advertised capability record is stale.

Protocols still stored in the advertised capability record:
  <none>
```

The important mismatch is:

- `Service.setup()` built an advertised record with no protocols.
- Before `switch.start()`, the same switch already supports Identify,
  Identify Push, and Waku Light Push.
- Any peer or discovery component relying on the advertised record would see
  incomplete capabilities.
