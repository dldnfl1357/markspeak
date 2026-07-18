#!/usr/bin/env ruby

require "fileutils"
require "open3"
require "tmpdir"

ROOT = File.expand_path("..", __dir__)
RUNNER = File.join(ROOT, "scripts", "run-ios-simulator-test.rb")
TEST_PATH = "integration_test/import_and_play_test.dart"
DEVICE_ID = "44BC051B-4A1F-482D-8585-6339DD53E8B6"
IOS_SUITE = File.join(ROOT, "app", "integration_test", "ios_ci_suite_test.dart")
IOS_WORKFLOWS = [
  File.join(ROOT, ".github", "workflows", "ci.yml"),
  File.join(ROOT, ".github", "workflows", "release-beta.yml"),
].freeze

def assert!(condition, message)
  raise message unless condition
end

def run_runner(
  directory,
  mode:,
  timeout_seconds: 2,
  recovery_mode: "success",
  runner_arguments: [],
  interrupt_after_seconds: nil
)
  flutter_state = File.join(directory, "flutter-state")
  flutter_log = File.join(directory, "flutter.log")
  xcrun_log = File.join(directory, "xcrun.log")
  flutter_term_log = File.join(directory, "flutter-term.log")
  File.write(flutter_state, "0\n")
  FileUtils.rm_f(flutter_log)
  FileUtils.rm_f(xcrun_log)
  FileUtils.rm_f(flutter_term_log)

  environment = {
    "FLUTTER_BIN" => File.join(directory, "flutter"),
    "XCRUN_BIN" => File.join(directory, "xcrun"),
    "FAKE_FLUTTER_MODE" => mode,
    "FAKE_FLUTTER_STATE" => flutter_state,
    "FAKE_FLUTTER_LOG" => flutter_log,
    "FAKE_FLUTTER_TERM_LOG" => flutter_term_log,
    "FAKE_XCRUN_MODE" => recovery_mode,
    "FAKE_XCRUN_LOG" => xcrun_log,
    "FAKE_XCRUN_STATE" => File.join(directory, "xcrun-state"),
    "MARKSPEAK_IOS_TEST_TIMEOUT_SECONDS" => timeout_seconds.to_s,
    "MARKSPEAK_IOS_RECOVERY_TIMEOUT_SECONDS" => "2",
  }
  command = [
    RUNNER,
    *runner_arguments,
    DEVICE_ID,
    TEST_PATH,
  ]

  if interrupt_after_seconds
    stdout = nil
    stderr = nil
    status = nil
    Open3.popen3(environment, *command) do |stdin, stdout_io, stderr_io, wait_thread|
      stdin.close
      child_start_deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
      until File.exist?(flutter_log) || !wait_thread.alive?
        break if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= child_start_deadline

        sleep 0.01
      end
      sleep interrupt_after_seconds
      Process.kill("TERM", wait_thread.pid)
      stdout = stdout_io.read
      stderr = stderr_io.read
      status = wait_thread.value
    end
  else
    stdout, stderr, status = Open3.capture3(environment, *command)
  end

  [stdout, stderr, status, flutter_log, xcrun_log, flutter_term_log]
end

suite_source = File.read(IOS_SUITE)
import_registration = suite_source.index("registerImportAndPlaybackIntegrationTest();")
screenshot_registration = suite_source.index("registerStoreScreenshotIntegrationTest();")
assert!(import_registration, "The iOS CI suite must register the import integration flow.")
assert!(screenshot_registration, "The iOS CI suite must register the screenshot integration flow.")
assert!(
  import_registration < screenshot_registration,
  "The stateful import flow must run before the synthetic screenshot flow.",
)

IOS_WORKFLOWS.each do |workflow_path|
  workflow_source = File.read(workflow_path)
  assert!(
    workflow_source.include?("ruby ../scripts/run-ios-simulator-test.rb") &&
      workflow_source.include?("--timeout-seconds 600") &&
      workflow_source.include?("integration_test/ios_ci_suite_test.dart"),
    "#{File.basename(workflow_path)} must run the bounded single-launch iOS suite.",
  )
  assert!(
    !workflow_source.include?("flutter test integration_test/store_screenshot_test.dart"),
    "#{File.basename(workflow_path)} must not restore the flaky second iOS app launch.",
  )
end

Dir.mktmpdir("markspeak-ios-test-runner-") do |directory|
  fake_flutter = File.join(directory, "flutter")
  File.write(
    fake_flutter,
    <<~'RUBY',
      #!/usr/bin/env ruby

      state_file = ENV.fetch("FAKE_FLUTTER_STATE")
      log_file = ENV.fetch("FAKE_FLUTTER_LOG")
      attempt = File.read(state_file).to_i + 1
      File.write(state_file, "#{attempt}\n")
      File.open(log_file, "a") { |file| file.puts(([Dir.pwd] + ARGV).join("\t")) }
      Signal.trap("TERM") do
        File.write(ENV.fetch("FAKE_FLUTTER_TERM_LOG"), "terminated\n")
        exit 0
      end

      case ENV.fetch("FAKE_FLUTTER_MODE")
      when "success"
        exit 0
      when "failure"
        warn "synthetic Flutter test failure"
        exit 7
      when "exit_124"
        exit 124
      when "timeout_once"
        sleep 30 if attempt == 1
        exit 0
      when "timeout_always"
        sleep 30
      else
        warn "unknown fake Flutter mode"
        exit 2
      end
    RUBY
  )
  FileUtils.chmod(0o755, fake_flutter)

  fake_xcrun = File.join(directory, "xcrun")
  File.write(
    fake_xcrun,
    <<~'RUBY',
      #!/usr/bin/env ruby

      File.open(ENV.fetch("FAKE_XCRUN_LOG"), "a") { |file| file.puts(ARGV.join("\t")) }
      mode = ENV.fetch("FAKE_XCRUN_MODE")
      if mode == "erase_failure" && ARGV[0, 2] == ["simctl", "erase"]
        exit 9
      end
      if mode == "exhaust_budget"
        state_file = ENV.fetch("FAKE_XCRUN_STATE")
        invocation = File.exist?(state_file) ? File.read(state_file).to_i + 1 : 1
        File.write(state_file, invocation.to_s)
        sleep 1.2
      end
    RUBY
  )
  FileUtils.chmod(0o755, fake_xcrun)

  stdout, stderr, status, flutter_log, xcrun_log = run_runner(directory, mode: "success")
  assert!(status.success?, "Expected a successful integration test to pass: #{stderr}")
  assert!(stdout.include?("attempt 1/2"), "The first attempt must be visible.")
  invocation = File.read(flutter_log).strip.split("\t")
  assert!(invocation == [File.join(ROOT, "app"), "test", "--no-pub", TEST_PATH, "-d", DEVICE_ID], "Unexpected Flutter invocation: #{invocation.inspect}")
  assert!(!File.exist?(xcrun_log), "A successful test must not reset the Simulator.")

  _stdout, stderr, status, flutter_log, xcrun_log = run_runner(directory, mode: "failure")
  assert!(status.exitstatus == 7, "A normal test failure must be preserved.")
  assert!(stderr.include?("exit code 7"), "A normal test failure must be actionable.")
  assert!(File.readlines(flutter_log).length == 1, "A normal test failure must not be retried.")
  assert!(!File.exist?(xcrun_log), "A normal test failure must not reset the Simulator.")

  _stdout, stderr, status, flutter_log, xcrun_log = run_runner(directory, mode: "exit_124")
  assert!(status.exitstatus == 124, "A child exit code 124 must be preserved.")
  assert!(stderr.include?("exit code 124"), "A child exit code 124 must remain visible.")
  assert!(File.readlines(flutter_log).length == 1, "A child exit code 124 must not be mistaken for a runner timeout.")
  assert!(!File.exist?(xcrun_log), "A child exit code 124 must not reset the Simulator.")

  _stdout, stderr, status, flutter_log, xcrun_log, flutter_term_log = run_runner(
    directory,
    mode: "timeout_always",
    timeout_seconds: 10,
    interrupt_after_seconds: 0.5,
  )
  assert!(status.exitstatus == 143, "A terminated runner must exit with code 143.")
  assert!(stderr.include?("received TERM"), "Runner termination must be visible.")
  assert!(File.readlines(flutter_log).length == 1, "A terminated runner must not retry.")
  assert!(File.read(flutter_term_log).include?("terminated"), "Runner termination must reach the child process group.")
  assert!(!File.exist?(xcrun_log), "A terminated runner must not reset the Simulator.")

  stdout, stderr, status, flutter_log, xcrun_log = run_runner(
    directory,
    mode: "timeout_once",
    timeout_seconds: 2,
    runner_arguments: ["--timeout-seconds", "1"],
  )
  assert!(status.success?, "A recovered timeout must pass: #{stderr}")
  assert!(stdout.include?("attempt 2/2"), "A timeout must produce exactly one visible retry.")
  assert!(stderr.include?("resetting the ephemeral Simulator"), "A timeout must explain recovery.")
  assert!(File.readlines(flutter_log).length == 2, "A timeout must retry exactly once.")
  recovery_commands = File.readlines(xcrun_log, chomp: true)
  assert!(
    recovery_commands == [
      "simctl\tshutdown\t#{DEVICE_ID}",
      "simctl\terase\t#{DEVICE_ID}",
      "simctl\tboot\t#{DEVICE_ID}",
      "simctl\tbootstatus\t#{DEVICE_ID}\t-b",
    ],
    "Unexpected Simulator recovery sequence: #{recovery_commands.inspect}",
  )

  _stdout, stderr, status, flutter_log, _xcrun_log = run_runner(
    directory,
    mode: "timeout_always",
    timeout_seconds: 1,
  )
  assert!(status.exitstatus == 124, "Two timeouts must fail with exit code 124.")
  assert!(stderr.include?("exit code 124"), "The final timeout must remain visible.")
  assert!(File.readlines(flutter_log).length == 2, "Timeout retries must remain bounded.")

  _stdout, stderr, status, flutter_log, _xcrun_log = run_runner(
    directory,
    mode: "timeout_once",
    timeout_seconds: 1,
    recovery_mode: "erase_failure",
  )
  assert!(status.exitstatus == 9, "A recovery failure must be preserved.")
  assert!(stderr.include?("recovery failed during erase"), "A recovery failure must identify its phase.")
  assert!(File.readlines(flutter_log).length == 1, "A failed recovery must not start a second test.")

  started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  _stdout, stderr, status, flutter_log, xcrun_log = run_runner(
    directory,
    mode: "timeout_once",
    timeout_seconds: 1,
    recovery_mode: "exhaust_budget",
    runner_arguments: ["--recovery-timeout-seconds", "2"],
  )
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
  assert!(status.exitstatus == 124, "An exhausted recovery budget must fail with exit code 124.")
  assert!(stderr.include?("recovery timed out after 2 seconds"), "The aggregate recovery timeout must be visible.")
  assert!(elapsed < 4, "Recovery commands must share one bounded timeout budget (#{elapsed.round(2)}s).")
  assert!(File.readlines(flutter_log).length == 1, "An exhausted recovery budget must not retry the test.")
  assert!(File.readlines(xcrun_log).length == 2, "Recovery must stop when its aggregate timeout is exhausted.")

  _stdout, stderr, status = Open3.capture3(RUNNER, "invalid device", TEST_PATH)
  assert!(status.exitstatus == 2, "An unsafe device ID must be rejected.")
  assert!(stderr.include?("unsupported characters"), "The device ID failure must be actionable.")

  _stdout, stderr, status = Open3.capture3(RUNNER, DEVICE_ID, "../outside.dart")
  assert!(status.exitstatus == 2, "A path outside integration_test must be rejected.")
  assert!(stderr.include?("must stay below"), "The path failure must be actionable.")

  _stdout, stderr, status = Open3.capture3(
    { "MARKSPEAK_IOS_TEST_TIMEOUT_SECONDS" => "0" },
    RUNNER,
    DEVICE_ID,
    TEST_PATH,
  )
  assert!(status.exitstatus == 2, "A zero timeout must be rejected.")
  assert!(stderr.include?("integer from 1 through 1800"), "The timeout failure must be actionable.")
end

puts "iOS Simulator integration test runner contracts passed."
