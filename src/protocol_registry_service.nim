# SPDX-License-Identifier: Apache-2.0 OR MIT

import std/[algorithm, strformat]
import chronos
import libp2p/builders
import libp2p/protocols/protocol
import libp2p/stream/connection

const WakuLightPushCodec = "/vac/waku/lightpush/2.0.0-beta1"

type
  CapabilityRecord = object
    peerId: string
    protocols: seq[string]

  FleetRegistry = ref object
    ## Stand-in for an app-specific discovery backend, RendezVous namespace, or
    ## fleet registry where peers publish their capabilities.
    published: seq[CapabilityRecord]

  CapabilityAdvertiserService = ref object of Service
    ## Downstream service that publishes this peer's capabilities once during
    ## setup so other peers can select nodes that support required protocols.
    registry: FleetRegistry
    requiredProtocols: seq[string]
    publishedDuringSetup: CapabilityRecord
    protocolsAtStart: seq[string]
    missingRequiredAtSetup: seq[string]

proc sortedCopy(values: seq[string]): seq[string] =
  result = values
  result.sort()

proc missing(have, required: seq[string]): seq[string] =
  for codec in required:
    if codec notin have:
      result.add(codec)

proc publish(registry: FleetRegistry, record: CapabilityRecord) =
  registry.published.add(record)

proc latest(registry: FleetRegistry): CapabilityRecord =
  doAssert registry.published.len > 0
  registry.published[^1]

method setup*(
    self: CapabilityAdvertiserService, switch: Switch
) {.raises: [ServiceSetupError].} =
  self.publishedDuringSetup = CapabilityRecord(
    peerId: $switch.peerInfo.peerId,
    protocols: sortedCopy(switch.peerInfo.protocols),
  )
  self.registry.publish(self.publishedDuringSetup)
  self.missingRequiredAtSetup =
    missing(self.publishedDuringSetup.protocols, self.requiredProtocols)

method start*(
    self: CapabilityAdvertiserService, switch: Switch
) {.async: (raises: [CancelledError]).} =
  ## The service can see the final protocol set here, but the advertised record
  ## has already been published during setup and is now stale.
  self.protocolsAtStart = sortedCopy(switch.peerInfo.protocols)

method stop*(
    self: CapabilityAdvertiserService, switch: Switch
) {.async: (raises: [CancelledError]).} =
  discard

proc printSnapshot(label: string, protocols: seq[string]) =
  echo label
  if protocols.len == 0:
    echo "  <none>"
  else:
    for protocol in protocols:
      echo "  ", protocol

proc printRecord(label: string, record: CapabilityRecord) =
  echo label
  echo "  peerId: ", record.peerId
  printSnapshot("  protocols:", record.protocols)

proc main() {.async: (raises: [CancelledError, LPError]).} =
  let fleetRegistry = FleetRegistry()
  let advertiser = CapabilityAdvertiserService(
    registry: fleetRegistry,
    requiredProtocols: @[WakuLightPushCodec],
  )

  let switch = SwitchBuilder
    .new()
    .withIdentifyPusher(false)
    .withServices(@[Service(advertiser)])
    .build()

  proc handleWakuLightPush(
      conn: Connection, proto: string
  ): Future[void] {.async: (raises: [CancelledError]).} =
    await conn.close()

  let wakuLightPush = LPProtocol.new(@[WakuLightPushCodec], handleWakuLightPush)
  switch.mount(wakuLightPush)

  let published = fleetRegistry.latest()
  printRecord("Capability record published during Service.setup():", published)
  echo ""
  echo "App mounted Waku Light Push before switch.start(): ", WakuLightPushCodec
  printSnapshot(
    "Actual switch protocols before switch.start():",
    sortedCopy(switch.peerInfo.protocols),
  )

  echo ""
  echo "Required protocols missing from published record: ",
    advertiser.missingRequiredAtSetup
  echo &"{WakuLightPushCodec} present before start: ",
    WakuLightPushCodec in switch.peerInfo.protocols

  if advertiser.missingRequiredAtSetup.len > 0 and
      WakuLightPushCodec in switch.peerInfo.protocols:
    echo ""
    echo "Discovery impact:"
    echo "  Other peers querying the registry would not learn that this node supports Waku Light Push."
    echo "  The local switch does support it before start, but the published capability record is stale."

  await switch.start()
  echo ""
  printSnapshot(
    "Protocols visible when Service.start() runs:",
    advertiser.protocolsAtStart,
  )
  printSnapshot(
    "Protocols still stored in the fleet registry:",
    fleetRegistry.latest().protocols,
  )
  await switch.stop()

waitFor main()
