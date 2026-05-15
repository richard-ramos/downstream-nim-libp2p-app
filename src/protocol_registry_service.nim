# SPDX-License-Identifier: Apache-2.0 OR MIT

import std/algorithm
import chronos
import libp2p/builders
import libp2p/protocols/protocol
import libp2p/stream/connection

const WakuLightPushCodec = "/vac/waku/lightpush/2.0.0-beta1"

type
  CapabilityRecord = object
    peerId: string
    protocols: seq[string]

  CapabilityAdvertiserService = ref object of Service
    ## This can be for example the Waku Capabilities build when starting up
    ## that are going to be used in the ENR
    myCapabilityRecord: CapabilityRecord

proc sortedCopy(values: seq[string]): seq[string] =
  result = values
  result.sort()

method setup*(
    self: CapabilityAdvertiserService, switch: Switch
) {.raises: [ServiceSetupError].} =
  # Service.setup() is the lifecycle hook where a service is expected to read
  # what it needs from Switch before the switch is started. A downstream service
  # may reasonably build an externally advertised node/capability record here.
  self.myCapabilityRecord = CapabilityRecord(
    peerId: $switch.peerInfo.peerId,
    protocols: sortedCopy(switch.peerInfo.protocols),
  )

method start*(
    self: CapabilityAdvertiserService, switch: Switch
) {.async: (raises: [CancelledError]).} =
  discard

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
  let advertiser = CapabilityAdvertiserService()

  let switch = SwitchBuilder
    .new()
    .withServices(@[Service(advertiser)])
    .build()

  # The builder called CapabilityAdvertiserService.setup() before returning the
  # switch, but downstream code can still mount application protocols before
  # switch.start(). That means setup() did not receive the final pre-start
  # protocol set.
  proc handleWakuLightPush(
      conn: Connection, proto: string
  ): Future[void] {.async: (raises: [CancelledError]).} =
    await conn.close()

  let wakuLightPush = LPProtocol.new(@[WakuLightPushCodec], handleWakuLightPush)
  switch.mount(wakuLightPush)

  let advertisedRecord = advertiser.myCapabilityRecord
  let advertisedRecordHasWaku = WakuLightPushCodec in advertisedRecord.protocols
  let switchHasWaku = WakuLightPushCodec in switch.peerInfo.protocols

  printRecord("Capability record built during Service.setup():", advertisedRecord)
  echo ""
  echo "App mounted Waku Light Push before switch.start(): ", WakuLightPushCodec
  printSnapshot(
    "Actual switch protocols before switch.start():",
    sortedCopy(switch.peerInfo.protocols),
  )

  echo ""
  echo "Waku Light Push present in advertised record: ", advertisedRecordHasWaku
  echo "Waku Light Push present before start: ", switchHasWaku

  if not advertisedRecordHasWaku and switchHasWaku:
    echo ""
    echo "Discovery impact:"
    echo "  Other peers reading the advertised record would not learn that this node supports Waku Light Push."
    echo "  The local switch does support it before start, but the advertised capability record is stale."

  await switch.start()
  echo ""
  printSnapshot(
    "Protocols still stored in the advertised capability record:",
    advertiser.myCapabilityRecord.protocols,
  )
  await switch.stop()

waitFor main()
