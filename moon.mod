name = "mizchi/v8"

version = "0.3.0"

readme = "README.md"

repository = "https://github.com/mizchi/v8.mbt"

license = "Apache-2.0"

keywords = [ "moonbit", "v8", "javascript", "runtime" ]

description = "MoonBit bindings for V8 aimed at prototyping MoonBit-first runtimes in the style of Node or Deno."

preferred_target = "native"

supported_targets = [ "native" ]

source = "src"

options(
  "--moonbit-unstable-prebuild": "src/scripts/prebuild.mjs",
  scripts: { "postadd": "bash src/scripts/postadd.sh" },
)
