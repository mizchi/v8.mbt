///|
fn test_run_plan(args : Array[String]) -> @oden_lib.OdenCliPlan {
  match @oden_lib.route_cli(args) {
    Ok(@oden_lib.OdenCliRoute::Exec(plan)) => plan
    _ => panic()
  }
}

///|
async fn ensure_dir(path : String) -> Unit {
  @fs.mkdir(path, permission=0o755, recursive=true) catch {
    _ => ()
  }
}

///|
async fn write_text_file(path : String, content : String) -> Unit {
  @fs.write_text(path, content, permission=0o644)
}

///|
fn cache_snapshot_path(target_dir : String) -> String {
  join_path(target_dir, "oden-run.snapshot.bin")
}

///|
fn new_run_runtime() -> Result[@v8.Runtime, String] {
  let runtime = @oden_lib.run_builder_new().build()
  guard runtime is Ok(_) else { return Err(runtime.unwrap_err().to_string()) }
  Ok(runtime.unwrap())
}

///|
async fn write_temp_run_module(
  dir : String,
  async_main~ : Bool = false,
) -> Unit {
  ensure_dir(dir)
  ensure_dir(dir + "/src")
  ensure_dir(dir + "/src/main")
  let moon_mod =
    #|name = "tmp/oden_run_fixture"
    #|version = "0.3.0"
    #|source = "src"
  write_text_file(dir + "/moon.mod", moon_mod)
  let moon_pkg = if async_main {
    (
      #|import {
      #|  "moonbitlang/core/async",
      #|}
      #|
      #|pkgtype(kind: "executable")
    )
  } else {
    "pkgtype(kind: \"executable\")"
  }
  write_text_file(dir + "/src/main/moon.pkg", moon_pkg)
  let main_source = if async_main {
    (
      #|async fn main {
      #|  println("start")
      #|  @async.sleep(0)
      #|  println("done")
      #|}
    )
  } else {
    (
      #|fn main {
      #|  println("hello")
      #|}
    )
  }
  write_text_file(dir + "/src/main/main.mbt", main_source)
}

///|
test "run invocation splits moon args and guest args" {
  let result = match
    parse_run_invocation(
      test_run_plan(["run", "app/main", "--release", "--", "foo", "bar"]),
      ".",
    ) {
    Ok(invocation) =>
      invocation.package_path +
      ":" +
      invocation.target_dir +
      ":" +
      invocation.moon_args.contains("--release").to_string() +
      ":" +
      invocation.moon_args.length().to_string() +
      ":" +
      invocation.guest_args.join(",")
    Err(err) => err
  }
  @debug.debug_inspect(result, content="app/main:.oden/run:true:3:foo,bar")
}

///|
test "read the JavaScript artifact reported by moon build" {
  let output =
    #|{"$message_type":"diagnostic","level":"warning"}
    #|{"$message_type":"artifact","target_backend":"native","path":"/tmp/main.exe"}
    #|{"$message_type":"artifact","target_backend":"js","path":"/tmp/main.js"}
  assert_eq(find_js_artifact(output).unwrap(), "/tmp/main.js")
  assert_true(find_js_artifact("") is Err(_))
}

///|
async test "built js runtime runner sets args and drains timeout" {
  let dir = "/tmp/mizchi_v8_oden_run_runtime_probe"
  ensure_dir(dir)
  let script_path = dir + "/entry.js"
  write_text_file(
    script_path, "globalThis.__args = Oden.args.slice(); globalThis.__ticks = []; setTimeout(() => { globalThis.__ticks.push('tick') }, 0);",
  )
  let result = match new_run_runtime() {
    Ok(runtime) => {
      defer runtime.dispose()
      let executed = run_built_js_on_runtime(runtime, script_path, ["a", "b"])
      guard executed is Ok(_) else { Err(executed.unwrap_err()) }
      let executed = executed.unwrap()
      match
        runtime.eval_json(
          "({ args: globalThis.__args, ticks: globalThis.__ticks })",
        ) {
        Ok(value) =>
          Ok(
            value +
            ":" +
            executed.exit_code.to_string() +
            ":" +
            executed.stdout_lines.length().to_string() +
            ":" +
            executed.stderr_lines.length().to_string(),
          )
        Err(err) => Err(err.to_string())
      }
    }
    Err(err) => Err(err.to_string())
  }
  @debug.debug_inspect(
    result,
    content="Ok(\"{\\\"args\\\":[\\\"a\\\",\\\"b\\\"],\\\"ticks\\\":[\\\"tick\\\"]}:0:0:0\")",
  )
}

///|
async test "built js runtime runner separates stdout stderr and exit code" {
  let dir = "/tmp/mizchi_v8_oden_run_stdio_probe"
  ensure_dir(dir)
  let script_path = dir + "/entry.js"
  write_text_file(
    script_path, "console.log('out'); console.error('err'); process.exitCode = 7;",
  )
  let result = match new_run_runtime() {
    Ok(runtime) => {
      defer runtime.dispose()
      let executed = run_built_js_on_runtime(runtime, script_path, [])
      guard executed is Ok(_) else { Err(executed.unwrap_err()) }
      let executed = executed.unwrap()
      Ok(
        executed.exit_code.to_string() +
        ":" +
        executed.stdout_lines.join(",") +
        ":" +
        executed.stderr_lines.join(","),
      )
    }
    Err(err) => Err(err.to_string())
  }
  @debug.debug_inspect(result, content="Ok(\"7:out:err\")")
}

///|
async test "built js runtime runner surfaces guest throw on stderr" {
  let dir = "/tmp/mizchi_v8_oden_run_throw_probe"
  ensure_dir(dir)
  let script_path = dir + "/entry.js"
  write_text_file(script_path, "throw new Error('boom');")
  let result = match new_run_runtime() {
    Ok(runtime) => {
      defer runtime.dispose()
      let executed = run_built_js_on_runtime(runtime, script_path, [])
      guard executed is Ok(_) else { Err(executed.unwrap_err()) }
      let executed = executed.unwrap()
      Ok(
        executed.exit_code.to_string() +
        ":" +
        executed.stdout_lines.length().to_string() +
        ":" +
        executed.stderr_lines.length().to_string() +
        ":" +
        executed.stderr_lines[0].contains("boom").to_string(),
      )
    }
    Err(err) => Err(err.to_string())
  }
  @debug.debug_inspect(result, content="Ok(\"1:0:1:true\")")
}

///|
async test "execute js run plan builds temp module and runs through v8" {
  let dir = "/tmp/mizchi_v8_oden_run_build_fixture"
  write_temp_run_module(dir, async_main=true)
  let result = execute_js_run_plan_in_cwd(test_run_plan(["run"]), dir)
  @debug.debug_inspect(result, content="Ok(0)")
}

///|
async test "run image cache is materialized under target dir" {
  let dir = "/tmp/mizchi_v8_oden_run_cache_probe"
  ensure_dir(dir)
  let target_dir = dir + "/.oden/run"
  let result = match load_run_runtime(target_dir) {
    Ok(runtime) => {
      defer runtime.dispose()
      match
        runtime.eval_json(
          "({ hasPrepareRun: typeof Oden.__prepareRun === 'function' })",
        ) {
        Ok(value) => Ok(value)
        Err(err) => Err(err.to_string())
      }
    }
    Err(err) => Err(err)
  }
  let cache_exists = @fs.read_binary(cache_snapshot_path(target_dir)) catch {
    _ => Default::default()
  }
  @debug.debug_inspect(
    result.map(value => value + ":" + (cache_exists.length() > 0).to_string()),
    content="Ok(\"{\\\"hasPrepareRun\\\":true}:true\")",
  )
}
