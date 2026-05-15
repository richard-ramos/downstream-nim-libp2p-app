version = "0.1.0"
author = "Richard Ramos"
description = "Downstream nim-libp2p service lifecycle reproduction app"
license = "MIT"
srcDir = "src"
bin = @["protocol_registry_service"]

requires "nim >= 2.2.6",
  "https://github.com/vacp2p/nim-libp2p.git#2ea5f65ed4d86989d4644354e0eef1cd743830e1"
