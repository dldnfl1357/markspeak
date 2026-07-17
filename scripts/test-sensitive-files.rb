#!/usr/bin/env ruby

require "open3"

ROOT = File.expand_path("..", __dir__)
MAX_SCANNED_BYTES = 2 * 1024 * 1024
LOG_CALL_PATTERN = /\b(?:debugPrint|print|log|[A-Za-z_]\w*\.log|(?:stdout|stderr)\.(?:write|writeln))\s*\(/
LOG_ALLOWLIST = {
  "app/lib/features/playback/presentation/speech_spike_page.dart" => 1,
}.freeze

def fail!(message)
  warn(message)
  exit(1)
end

tracked_output, status = Open3.capture2("git", "-C", ROOT, "ls-files", "-z")
fail!("Unable to enumerate Git-tracked files.") unless status.success?
tracked_paths = tracked_output.split("\0").reject(&:empty?)

forbidden_paths = tracked_paths.select do |relative_path|
  basename = File.basename(relative_path)
  forbidden_environment = basename == ".env" ||
    (basename.start_with?(".env.") && basename != ".env.example")
  forbidden_environment || relative_path.match?(
    %r{(?:\A|/)(?:
      key\.properties|
      google-services\.json|
      GoogleService-Info\.plist|
      [^/]*(?:service[-_]?account|credentials)[^/]*\.json|
      [^/]+\.(?:jks|keystore|p8|p12|pfx|mobileprovision)
    )\z}ix,
  )
end
fail!("Forbidden sensitive files are Git-tracked:\n#{forbidden_paths.join("\n")}") unless forbidden_paths.empty?

private_key_pattern = Regexp.new(
  "-----BEGIN " + "(?:RSA |EC |DSA |OPENSSH |ENCRYPTED )?" + "PRIVATE KEY-----",
)
service_account_value = ["service", "account"].join("_")
private_key_field = ["private", "key"].join("_")
service_account_pattern = /"type"\s*:\s*"#{Regexp.escape(service_account_value)}"/
private_key_field_pattern = /"#{Regexp.escape(private_key_field)}"\s*:/
content_violations = []
scanned_count = 0

tracked_paths.each do |relative_path|
  absolute_path = File.join(ROOT, relative_path)
  next unless File.file?(absolute_path) && !File.symlink?(absolute_path)
  next if File.size(absolute_path) > MAX_SCANNED_BYTES

  content = File.binread(absolute_path)
  next if content.include?("\0")

  scanned_count += 1
  if content.match?(private_key_pattern) ||
      (content.match?(service_account_pattern) && content.match?(private_key_field_pattern))
    content_violations << relative_path
  end
end
fail!("Tracked files contain private signing material:\n#{content_violations.join("\n")}") unless content_violations.empty?

log_calls = Hash.new(0)
Dir.glob(File.join(ROOT, "app", "lib", "**", "*.dart")).each do |path|
  File.foreach(path) do |line|
    log_calls[path.delete_prefix("#{ROOT}/")] += 1 if line.match?(LOG_CALL_PATTERN)
  end
end
fail!("Production logging calls changed; review the privacy allowlist: #{log_calls.inspect}.") unless log_calls == LOG_ALLOWLIST

allowlisted_log = File.read(File.join(ROOT, LOG_ALLOWLIST.keys.first))
safe_payload = %q('speech_engine_event=$message utterance_id=${event.utteranceId}',)
fail!("The allowlisted TTS diagnostic log no longer uses the reviewed metadata-only payload.") unless allowlisted_log.include?(safe_payload)

puts "Sensitive-file and logging contracts passed for #{tracked_paths.length} tracked paths (#{scanned_count} text files scanned)."
