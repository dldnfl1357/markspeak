#!/usr/bin/env ruby

require "json"
require "uri"

ROOT = File.expand_path("..", __dir__)
METADATA_PATH = File.join(ROOT, "store", "metadata.json")

def fail!(message)
  warn(message)
  exit(1)
end

def assert!(condition, message)
  fail!(message) unless condition
end

def character_count(value)
  value.each_char.count
end

def validate_text!(label, value, maximum:, minimum: 1, bytes: false)
  assert!(value.is_a?(String), "#{label} must be a string.")
  length = bytes ? value.bytesize : character_count(value)
  unit = bytes ? "bytes" : "characters"
  assert!(length >= minimum, "#{label} must contain at least #{minimum} #{unit}.")
  assert!(length <= maximum, "#{label} exceeds #{maximum} #{unit}: #{length}.")
  assert!(!value.match?(/[<>]/), "#{label} must be plain text without HTML.")
  assert!(!value.match?(/\b(?:TODO|TBD)\b|example\.com/i), "#{label} contains placeholder text.")
  length
end

def validate_https_url!(label, value, expected_path)
  uri = URI.parse(value)
  assert!(uri.is_a?(URI::HTTPS), "#{label} must use HTTPS.")
  assert!(uri.host == "dldnfl1357.github.io", "#{label} must use the configured GitHub Pages host.")
  assert!(uri.path == expected_path, "#{label} has an unexpected path.")
  assert!(uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil?, "#{label} must not contain credentials, a query, or a fragment.")
  assert!(value == "https://dldnfl1357.github.io#{expected_path}", "#{label} must match the canonical public URL.")
rescue URI::InvalidURIError
  fail!("#{label} is not a valid URL.")
end

metadata = JSON.parse(File.read(METADATA_PATH))
assert!(metadata.fetch("schema_version") == 1, "Unsupported store metadata schema.")
assert!(metadata.fetch("ready_for_submission") == false, "Store metadata must remain draft until public URLs and binaries are reviewed.")

app = metadata.fetch("app")
assert!(app.fetch("name") == "MarkSpeak", "Store app name must match the installed display name.")
assert!(app.fetch("package_name") == "com.woori.markspeak", "Store package identifier changed unexpectedly.")
validate_https_url!("Privacy policy URL", app.fetch("privacy_policy_url"), "/markspeak/privacy-policy.html")
validate_https_url!("Support URL", app.fetch("support_url"), "/markspeak/support.html")

expected_locales = ["ko-KR"]
google_locales = metadata.fetch("google_play").fetch("locales")
apple_locales = metadata.fetch("app_store").fetch("locales")
assert!(google_locales.keys.sort == expected_locales, "Google Play submission locale must remain ko-KR until the app UI is localized.")
assert!(apple_locales.keys.sort == expected_locales, "App Store submission locale must remain ko-KR until the app UI is localized.")
assert!(metadata.fetch("deferred_locales").keys == ["en-US"], "English store metadata must remain explicitly deferred.")

counts = []
google_locales.each do |locale, fields|
  assert!(fields.fetch("app_name") == app.fetch("name"), "Google #{locale} name must match the installed display name.")
  counts << ["Google #{locale} name", validate_text!("Google #{locale} name", fields.fetch("app_name"), maximum: 30)]
  counts << ["Google #{locale} short", validate_text!("Google #{locale} short description", fields.fetch("short_description"), maximum: 80)]
  counts << ["Google #{locale} full", validate_text!("Google #{locale} full description", fields.fetch("full_description"), maximum: 4_000)]
end

apple_locales.each do |locale, fields|
  assert!(fields.fetch("name") == app.fetch("name"), "Apple #{locale} name must match the installed display name.")
  counts << ["Apple #{locale} name", validate_text!("Apple #{locale} name", fields.fetch("name"), minimum: 2, maximum: 30)]
  counts << ["Apple #{locale} subtitle", validate_text!("Apple #{locale} subtitle", fields.fetch("subtitle"), maximum: 30)]
  counts << ["Apple #{locale} promotional", validate_text!("Apple #{locale} promotional text", fields.fetch("promotional_text"), maximum: 170)]
  counts << ["Apple #{locale} description", validate_text!("Apple #{locale} description", fields.fetch("description"), maximum: 4_000)]
  counts << ["Apple #{locale} keywords", validate_text!("Apple #{locale} keywords", fields.fetch("keywords"), maximum: 100, bytes: true)]
end

ko_descriptions = {
  "Google" => google_locales.fetch("ko-KR").fetch("full_description"),
  "Apple" => apple_locales.fetch("ko-KR").fetch("description")
}
ko_descriptions.each do |store, description|
  assert!(description.include?("백그라운드와 잠금 화면 연속 재생은 보장하지 않습니다"), "#{store} Korean listing must disclose the foreground-only MVP boundary.")
  assert!(description.include?("외부 원본은 수정하거나 삭제하지 않습니다"), "#{store} Korean listing must disclose source-file preservation.")
end

privacy = metadata.fetch("privacy_review")
%w[draft_only requires_binary_and_sdk_review_each_release].each do |field|
  assert!(privacy.fetch(field) == true, "Privacy review field #{field} must remain true.")
end
%w[developer_collects_data developer_shares_data tracking account_creation].each do |field|
  assert!(privacy.fetch(field) == false, "Privacy draft field #{field} changed; perform a binary review before updating it.")
end

privacy_html = File.read(File.join(ROOT, "docs", "privacy-policy.html"))
support_html = File.read(File.join(ROOT, "docs", "support.html"))
dart_notice = File.read(File.join(ROOT, "app", "lib", "features", "about", "presentation", "privacy_and_support_page.dart"))
normalized_privacy_html = privacy_html.gsub(/\s+/, " ")

[
  [privacy_html, "com.woori.markspeak", "Public privacy policy must identify the app package."],
  [normalized_privacy_html, "does not collect or transmit user data", "Public privacy policy must state the developer collection boundary."],
  [privacy_html, app.fetch("support_url"), "Public privacy policy must link to support."],
  [support_html, "github.com/dldnfl1357/markspeak/issues", "Public support page must link to the issue tracker."],
  [dart_notice, "사용자 데이터를 수집하거나", "In-app privacy notice must state the collection boundary."],
  [dart_notice, "https://github.com/dldnfl1357/markspeak/issues", "In-app privacy notice must expose the support route."]
].each do |content, required_text, message|
  assert!(content.include?(required_text), message)
end

puts "Store metadata contracts passed."
counts.each { |label, length| puts "#{label}: #{length}" }
