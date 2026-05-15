# Downstream nim-libp2p app

Small downstream app that demonstrates a service publishing the switch protocol
set during `Service.setup()`, before an application protocol is mounted.

## Install

```sh
nimble install git@github.com:richard-ramos/downstream-nim-libp2p-app.git
```

This builds and installs the `protocol_registry_service` binary.

## Run

```sh
protocol_registry_service
```
