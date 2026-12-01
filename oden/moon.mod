name = "mizchi/oden"

version = "0.3.0"

import {
  "mizchi/v8@0.3.0",
}

readme = "README.md"

repository = "https://github.com/mizchi/v8.mbt/tree/main/oden"

license = "Apache-2.0"

keywords = [ "moonbit", "v8", "runtime", "cli" ]

description = "Oden CLI/runtime prototype developed as a separate MoonBit module on top of mizchi/v8."

source = "src"

preferred_target = "native"

supported_targets = [ "native" ]

options("--moonbit-unstable-prebuild": "scripts/prebuild.mjs")
