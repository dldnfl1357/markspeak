#!/usr/bin/env ruby

require "fileutils"
require "open3"
require "tmpdir"

ROOT = File.expand_path("..", __dir__)
CHECKER = File.join(ROOT, "scripts", "measure-android-cold-start.sh")

def assert!(condition, message)
  raise message unless condition
end

def run_checker(fake_adb, state_file, *arguments, **environment)
  File.write(state_file, "0\n")
  Open3.capture3(
    {
      "ADB_BIN" => fake_adb,
      "FAKE_ADB_STATE" => state_file,
      "FAKE_ADB_LOG" => "#{state_file}.log",
      "FAKE_ADB_MODE" => "success",
      "FAKE_ADB_TIMES" => "1800,2200,1900,2100,2000",
    }.merge(environment.transform_keys(&:to_s).transform_values(&:to_s)),
    CHECKER,
    *arguments,
  )
end

Dir.mktmpdir("markspeak-cold-start-test-") do |directory|
  fake_adb = File.join(directory, "adb")
  state_file = File.join(directory, "state")
  File.write(
    fake_adb,
    <<~'RUBY',
      #!/usr/bin/env ruby

      mode = ENV.fetch("FAKE_ADB_MODE", "success")
      state_file = ENV.fetch("FAKE_ADB_STATE")
      log_file = ENV.fetch("FAKE_ADB_LOG")
      File.open(log_file, "a") { |file| file.puts(ARGV.join("\t")) }

      unless ARGV[0] == "-s" && ARGV[1]
        warn "expected an explicit device"
        exit 2
      end
      command = ARGV.drop(2)

      case command
      when ["get-state"]
        puts(mode == "offline" ? "offline" : "device")
      when ["shell", "getprop", "sys.boot_completed"]
        puts(mode == "not_booted" ? "0" : "1")
      when ["shell", "pm", "path", "com.woori.markspeak"]
        exit 1 if mode == "not_installed"
        puts "package:/data/app/com.woori.markspeak/base.apk"
      when ["shell", "dumpsys", "package", "com.woori.markspeak"]
        flags = mode == "debug" ? "DEBUGGABLE HAS_CODE" : "HAS_CODE"
        puts "versionCode=17 minSdk=23 targetSdk=35" unless mode == "missing_version"
        puts "versionName=0.1.0" unless mode == "missing_version"
        puts "pkgFlags=[ #{flags} ]"
      when ["shell", "getprop", "ro.product.manufacturer"]
        puts "Example"
      when ["shell", "getprop", "ro.product.model"]
        puts "Midrange Phone"
      when ["shell", "getprop", "ro.build.version.release"]
        puts "15"
      when ["shell", "getprop", "ro.build.version.sdk"]
        puts "35"
      when ["shell", "getprop", "ro.product.cpu.abi"]
        puts "arm64-v8a"
      when ["shell", "getprop", "ro.kernel.qemu"]
        puts ENV.fetch("FAKE_ADB_QEMU", "0")
      when ["shell", "am", "force-stop", "com.woori.markspeak"]
        # Cleanup is intentionally accepted without changing persisted data.
      else
        if command[0, 3] == ["shell", "am", "start"]
          exit 3 if mode == "launch_failure"

          index = File.read(state_file).to_i
          times = ENV.fetch("FAKE_ADB_TIMES").split(",")
          total_time = times.fetch(index)
          File.write(state_file, "#{index + 1}\n")
          puts "Status: #{mode == "bad_status" ? "error" : "ok"}"
          activity = mode == "bad_activity" ? "com.example.wrong/.MainActivity" : "com.woori.markspeak/.MainActivity"
          puts "Activity: #{activity}"
          puts "TotalTime: #{total_time}" unless mode == "malformed"
          puts "Complete"
        else
          warn "unexpected fake adb command: #{command.inspect}"
          exit 2
        end
      end
    RUBY
  )
  FileUtils.chmod(0o755, fake_adb)

  stdout, stderr, status = run_checker(
    fake_adb,
    state_file,
    "physical-device-1",
  )
  assert!(status.success?, "Expected valid measurements to pass: #{stderr}")
  assert!(stdout.include?("evidence_scope=physical_device_release_candidate"), "Missing physical-device evidence scope.")
  assert!(stdout.include?("measurement_boundary=launcher_intent_to_activity_display_not_document_list_ready"), "Measurement boundary must remain explicit.")
  assert!(stdout.include?("median_total_ms=2000"), "Unexpected median output.")
  assert!(stdout.include?("worst_total_ms=2200"), "Unexpected worst output.")
  assert!(stdout.include?("median_target_met=true"), "Expected median target to pass.")
  launch_lines = File.readlines("#{state_file}.log").grep(/\tshell\tam\tstart\t/)
  assert!(launch_lines.length == 5, "Expected exactly five measured launches.")
  assert!(launch_lines.all? { |line| line.include?("\t-W\t-S\t") }, "Every launch must wait and force-stop.")
  assert!(launch_lines.all? { |line| line.include?("android.intent.category.LAUNCHER") }, "Every launch must use the launcher intent.")

  stdout, stderr, status = run_checker(
    fake_adb,
    state_file,
    "physical-device-1",
    FAKE_ADB_TIMES: "2100,2200,2300,2400,2500",
  )
  assert!(status.success?, "A missed performance target must remain reportable: #{stderr}")
  assert!(stdout.include?("median_target_met=false"), "Expected a visible target miss.")

  stdout, stderr, status = run_checker(
    fake_adb,
    state_file,
    "emulator-5554",
    FAKE_ADB_QEMU: "1",
  )
  assert!(status.success?, "Expected an emulator baseline to remain measurable: #{stderr}")
  assert!(stdout.include?("evidence_scope=emulator_baseline_not_release_qa"), "Emulator output must not claim release QA evidence.")

  failure_cases = [
    [["physical-device-1", "6"], {}, "odd integer from 5 through 25"],
    [["invalid device"], {}, "unsupported characters"],
    [["physical-device-1"], { FAKE_ADB_MODE: "offline" }, "not ready"],
    [["physical-device-1"], { FAKE_ADB_MODE: "not_booted" }, "has not completed booting"],
    [["physical-device-1"], { FAKE_ADB_MODE: "not_installed" }, "Install the MarkSpeak release candidate"],
    [["physical-device-1"], { FAKE_ADB_MODE: "debug" }, "Debuggable builds are not valid"],
    [["physical-device-1"], { FAKE_ADB_MODE: "missing_version" }, "Unable to identify the installed MarkSpeak release version"],
    [["physical-device-1"], { FAKE_ADB_MODE: "malformed" }, "invalid TotalTime"],
    [["physical-device-1"], { FAKE_ADB_MODE: "bad_status" }, "did not report a successful launch"],
    [["physical-device-1"], { FAKE_ADB_MODE: "bad_activity" }, "opened an unexpected activity"],
    [["physical-device-1"], { FAKE_ADB_MODE: "launch_failure" }, "failed to launch"],
  ]
  failure_cases.each do |arguments, environment, expected_message|
    _stdout, stderr, status = run_checker(
      fake_adb,
      state_file,
      *arguments,
      **environment,
    )
    assert!(!status.success?, "Expected failure for #{expected_message}.")
    assert!(stderr.include?(expected_message), "Missing failure message: #{expected_message}.")
  end

  _stdout, stderr, status = Open3.capture3(
    { "ADB_BIN" => File.join(directory, "missing-adb") },
    CHECKER,
    "physical-device-1",
  )
  assert!(!status.success?, "Expected a missing adb executable to fail.")
  assert!(stderr.include?("adb executable was not found"), "Missing adb failure was not actionable.")
end

puts "Android cold-start measurement contract tests passed."
