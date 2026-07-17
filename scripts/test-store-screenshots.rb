#!/usr/bin/env ruby

require "digest"
require "json"

ROOT = File.expand_path("..", __dir__)
SCREENSHOT_ROOT = File.join(ROOT, "store", "screenshots")
MANIFEST_PATH = File.join(SCREENSHOT_ROOT, "manifest.json")
PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b
EXPECTED_IDS = %w[
  01-empty-library
  02-document-library
  03-markdown-reader
  04-reading-settings
  05-privacy-and-support
].freeze
IOS_PORTRAIT_SIZES = [[1260, 2736], [1290, 2796], [1320, 2868]].freeze
ALLOWED_STATUSES = %w[pending candidate approved].freeze

def fail!(message)
  warn(message)
  exit(1)
end

def png_info(path)
  data = File.binread(path, 33)
  fail!("Store screenshot is not a valid PNG: #{path}") unless data.start_with?(PNG_SIGNATURE)
  fail!("Store screenshot PNG is missing its IHDR chunk: #{path}") unless data.byteslice(12, 4) == "IHDR"
  {
    width: data.byteslice(16, 4).unpack1("N"),
    height: data.byteslice(20, 4).unpack1("N"),
    bit_depth: data.getbyte(24),
    color_type: data.getbyte(25)
  }
end

def validate_png!(path, platform)
  fail!("Store screenshot is missing or empty: #{path}") unless File.file?(path) && File.size?(path)
  info = png_info(path)
  fail!("Store screenshot must use 8-bit color: #{path}") unless info[:bit_depth] == 8
  fail!("Store screenshot must be an opaque RGB PNG: #{path}") unless info[:color_type] == 2

  size = [info[:width], info[:height]]
  case platform
  when "ios"
    fail!("iOS 6.9-inch screenshot has an unsupported size #{size.join("x")}: #{path}") unless IOS_PORTRAIT_SIZES.include?(size)
  when "android"
    fail!("Android phone screenshot must be 1080x1920: #{path}") unless size == [1080, 1920]
  else
    fail!("Unknown screenshot platform: #{platform}")
  end
end

manifest = JSON.parse(File.read(MANIFEST_PATH))
fail!("Store screenshot manifest schema must be version 1.") unless manifest["schema_version"] == 1
fail!("Store screenshot fixtures must be synthetic-only.") unless manifest["fixture_policy"] == "synthetic-only"
ready = manifest["ready_for_submission"]
fail!("ready_for_submission must be a boolean.") unless ready == true || ready == false

platforms = manifest.fetch("platforms")
fail!("Store screenshot manifest must contain only iOS and Android sets.") unless platforms.keys.sort == %w[android ios]
referenced_files = []
all_approved = true

platforms.each do |platform, configuration|
  captures = configuration.fetch("captures")
  ids = captures.map { |capture| capture.fetch("id") }
  fail!("#{platform} screenshot order or set is invalid.") unless ids == EXPECTED_IDS

  alt_texts = captures.map { |capture| capture.fetch("alt_text_ko").strip }
  fail!("#{platform} screenshot alt text must be unique.") unless alt_texts.uniq.length == alt_texts.length

  captures.each do |capture|
    alt_text = capture.fetch("alt_text_ko").strip
    fail!("Screenshot alt text must be 1..140 characters: #{capture.fetch("id")}") unless (1..140).cover?(alt_text.length)

    status = capture.fetch("status")
    fail!("Invalid screenshot status '#{status}'.") unless ALLOWED_STATUSES.include?(status)
    all_approved &&= status == "approved"

    relative_path = capture.fetch("file")
    fail!("Screenshot paths must be relative PNG paths: #{relative_path}") if relative_path.start_with?("/") || File.extname(relative_path).downcase != ".png"
    path = File.expand_path(relative_path, SCREENSHOT_ROOT)
    fail!("Screenshot path escapes store/screenshots: #{relative_path}") unless path.start_with?("#{SCREENSHOT_ROOT}/")
    referenced_files << path

    if status == "pending"
      fail!("Pending screenshot must not declare a SHA-256: #{relative_path}") if capture.key?("sha256")
      fail!("Pending screenshot must not leave a stale file: #{relative_path}") if File.exist?(path)
    else
      validate_png!(path, platform)
      expected_hash = capture.fetch("sha256")
      fail!("Screenshot SHA-256 is malformed: #{relative_path}") unless expected_hash.match?(/\A[0-9a-f]{64}\z/)
      actual_hash = Digest::SHA256.file(path).hexdigest
      fail!("Store screenshot changed without review: #{relative_path}") unless actual_hash == expected_hash
    end
  end
end

actual_files = Dir.glob(File.join(SCREENSHOT_ROOT, "**", "*.png")).sort
expected_files = referenced_files.select { |path| File.exist?(path) }.sort
fail!("Store screenshot directory contains files not tracked by the manifest.") unless actual_files == expected_files
fail!("Submission readiness requires every screenshot to be approved.") if ready && !all_approved

puts "Store screenshot contract passed."
puts "Validated #{expected_files.length} candidate/approved files; ready_for_submission=#{ready}."
