#!/usr/bin/env ruby

require "optparse"

TIMEOUT_EXIT_CODE = 124
DEFAULT_TEST_TIMEOUT_SECONDS = 480
DEFAULT_RECOVERY_TIMEOUT_SECONDS = 120
CommandResult = Struct.new(:exit_code, :timed_out, :interrupted, keyword_init: true)

$stdout.sync = true
$stderr.sync = true
$markspeak_ios_runner_signal = nil
Signal.trap("INT") { $markspeak_ios_runner_signal ||= "INT" }
Signal.trap("TERM") { $markspeak_ios_runner_signal ||= "TERM" }

def positive_seconds(value, label)
  seconds = value.is_a?(Integer) ? value : Integer(value, 10)
  raise ArgumentError unless seconds.between?(1, 1_800)

  seconds
rescue ArgumentError, TypeError
  warn "#{label} must be an integer from 1 through 1800."
  exit 2
end

def exit_code(process_status)
  process_status.exitstatus || 128 + process_status.termsig
end

def terminate_process_group(process_id)
  Process.kill("TERM", -process_id)
rescue Errno::ESRCH
  nil
ensure
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
  loop do
    waited = Process.waitpid2(process_id, Process::WNOHANG)
    break if waited
    break if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

    sleep 0.1
  rescue Errno::ECHILD
    break
  end

  begin
    Process.kill("KILL", -process_id)
  rescue Errno::ESRCH
    nil
  end
  begin
    Process.waitpid(process_id)
  rescue Errno::ECHILD
    nil
  end
end

def run_bounded(command, timeout_seconds:, working_directory:)
  process_id = Process.spawn(*command, chdir: working_directory, pgroup: true)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout_seconds

  loop do
    if $markspeak_ios_runner_signal
      signal_name = $markspeak_ios_runner_signal
      warn "Runner received #{signal_name}; terminating the active command."
      terminate_process_group(process_id)
      return CommandResult.new(
        exit_code: signal_name == "INT" ? 130 : 143,
        timed_out: false,
        interrupted: true,
      )
    end

    waited = Process.waitpid2(process_id, Process::WNOHANG)
    if waited
      return CommandResult.new(
        exit_code: exit_code(waited.last),
        timed_out: false,
        interrupted: false,
      )
    end

    if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      warn "Command timed out after #{timeout_seconds} seconds."
      terminate_process_group(process_id)
      return CommandResult.new(
        exit_code: TIMEOUT_EXIT_CODE,
        timed_out: true,
        interrupted: false,
      )
    end

    sleep 0.2
  end
rescue Errno::ENOENT
  warn "Executable was not found: #{command.first}"
  CommandResult.new(exit_code: 127, timed_out: false, interrupted: false)
end

def recover_simulator(xcrun, device_id, timeout_seconds, repository_root)
  recovery_deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout_seconds
  remaining_seconds = lambda do
    remaining = recovery_deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
    if remaining <= 0
      warn "Simulator recovery timed out after #{timeout_seconds} seconds."
      return nil
    end

    remaining
  end

  shutdown_timeout_seconds = remaining_seconds.call
  return TIMEOUT_EXIT_CODE unless shutdown_timeout_seconds

  shutdown_result = run_bounded(
    [xcrun, "simctl", "shutdown", device_id],
    timeout_seconds: shutdown_timeout_seconds,
    working_directory: repository_root,
  )
  return shutdown_result.exit_code if shutdown_result.interrupted
  if shutdown_result.timed_out
    warn "Simulator recovery timed out after #{timeout_seconds} seconds during shutdown."
    return TIMEOUT_EXIT_CODE
  end

  unless shutdown_result.exit_code.zero?
    warn "Simulator shutdown returned #{shutdown_result.exit_code}; continuing with erase."
  end

  [
    [xcrun, "simctl", "erase", device_id],
    [xcrun, "simctl", "boot", device_id],
    [xcrun, "simctl", "bootstatus", device_id, "-b"],
  ].each do |command|
    command_timeout_seconds = remaining_seconds.call
    return TIMEOUT_EXIT_CODE unless command_timeout_seconds

    command_result = run_bounded(
      command,
      timeout_seconds: command_timeout_seconds,
      working_directory: repository_root,
    )
    return command_result.exit_code if command_result.interrupted
    if command_result.timed_out
      warn "Simulator recovery timed out after #{timeout_seconds} seconds during #{command[2]}."
      return TIMEOUT_EXIT_CODE
    end

    next if command_result.exit_code.zero?

    warn "Simulator recovery failed during #{command[2]} with exit code #{command_result.exit_code}."
    return command_result.exit_code
  end

  0
end

test_timeout_seconds = positive_seconds(
  ENV.fetch("MARKSPEAK_IOS_TEST_TIMEOUT_SECONDS", DEFAULT_TEST_TIMEOUT_SECONDS.to_s),
  "iOS Simulator test timeout",
)
recovery_timeout_seconds = positive_seconds(
  ENV.fetch("MARKSPEAK_IOS_RECOVERY_TIMEOUT_SECONDS", DEFAULT_RECOVERY_TIMEOUT_SECONDS.to_s),
  "iOS Simulator recovery timeout",
)

OptionParser.new do |parser|
  parser.banner = "Usage: run-ios-simulator-test.rb [options] <device-id> <integration-test-path>"
  parser.on("--timeout-seconds SECONDS", Integer) do |seconds|
    test_timeout_seconds = positive_seconds(seconds, "iOS Simulator test timeout")
  end
  parser.on("--recovery-timeout-seconds SECONDS", Integer) do |seconds|
    recovery_timeout_seconds = positive_seconds(seconds, "iOS Simulator recovery timeout")
  end
end.parse!

unless ARGV.length == 2
  warn "Usage: run-ios-simulator-test.rb [options] <device-id> <integration-test-path>"
  exit 2
end

device_id, test_path = ARGV
unless device_id.match?(/\A[A-Za-z0-9._:-]+\z/)
  warn "iOS Simulator device ID contains unsupported characters."
  exit 2
end
unless test_path.match?(%r{\Aintegration_test/[A-Za-z0-9_./-]+\.dart\z}) &&
       !test_path.split("/").include?("..")
  warn "Integration test path must stay below app/integration_test and end in .dart."
  exit 2
end

repository_root = File.expand_path("..", __dir__)
app_root = File.join(repository_root, "app")
unless File.file?(File.join(app_root, test_path))
  warn "Integration test file does not exist: #{test_path}"
  exit 2
end

flutter = ENV.fetch("FLUTTER_BIN", "flutter")
xcrun = ENV.fetch("XCRUN_BIN", "xcrun")
test_command = [flutter, "test", "--no-pub", test_path, "-d", device_id]

2.times do |attempt_index|
  attempt = attempt_index + 1
  puts "Running #{test_path} on iOS Simulator (attempt #{attempt}/2, timeout #{test_timeout_seconds}s)."
  test_result = run_bounded(
    test_command,
    timeout_seconds: test_timeout_seconds,
    working_directory: app_root,
  )
  exit 0 if test_result.exit_code.zero?

  if !test_result.timed_out || attempt == 2
    warn "iOS Simulator integration test failed with exit code #{test_result.exit_code}."
    exit test_result.exit_code
  end

  warn "iOS Simulator integration test timed out; resetting the ephemeral Simulator before one retry."
  recovery_status = recover_simulator(
    xcrun,
    device_id,
    recovery_timeout_seconds,
    repository_root,
  )
  exit recovery_status unless recovery_status.zero?
end
