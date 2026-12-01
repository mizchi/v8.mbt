import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";

const v8Root = new URL("../../", import.meta.url);
const linkPath = fileURLToPath(
  new URL("target/rusty_v8_bridge/release/librusty_v8_bridge.link", v8Root),
);
const systemFlags = {
  darwin: "-lc++ -pthread -framework CoreFoundation",
  linux: "-lstdc++ -ldl -pthread -lm",
}[process.platform];
if (systemFlags === undefined) {
  throw new Error(`Oden does not support host platform ${process.platform}`);
}

if (!existsSync(linkPath)) {
  const buildScript = fileURLToPath(new URL("src/scripts/build-rusty-v8.sh", v8Root));
  const stamp = fileURLToPath(new URL("src/build-stamps/rusty_v8_build.stamp", v8Root));
  const result = spawnSync("bash", [buildScript, stamp], {
    cwd: v8Root,
    stdio: ["ignore", 2, 2],
  });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status ?? 1);
}

const library = `'${linkPath.replaceAll("'", "'\\''")}'`;
process.stdout.write(JSON.stringify({
  vars: { MIZCHI_V8_CC_LINK_FLAGS: `${library} ${systemFlags}` },
}));
