#!/usr/bin/env ruby

require "digest"

ROOT = File.expand_path("..", __dir__)
REQUIREMENTS_PATH = File.join(ROOT, "docs", "01-requirements.md")
TRACEABILITY_PATH = File.join(ROOT, "docs", "09-requirement-traceability.md")
REQUIREMENT_ROW = /^\|\s*((?:FR|NFR)-\d{3})\s*\|/
TRACEABILITY_ROW = /^\|\s*((?:FR|NFR)-\d{3})\s*\|\s*(.*?)\s*\|\s*(.*?)\s*\|\s*$/

def fail!(message)
  warn(message)
  exit(1)
end

def assert!(condition, message)
  fail!(message) unless condition
end

requirements = File.read(REQUIREMENTS_PATH)
p0_section = requirements[/^### 3\.1 MVP\/P0$.*?(?=^### 3\.3 후속\/P1$)/m]
assert!(!p0_section.nil?, "Unable to locate the complete P0 requirements section.")
requirement_lines = p0_section.lines(chomp: true).filter_map do |line|
  line.strip if line.match?(REQUIREMENT_ROW)
end
assert!(!requirement_lines.empty?, "No P0 requirement rows were found.")

requirement_ids = requirement_lines.map { |line| line.match(REQUIREMENT_ROW)[1] }
duplicates = requirement_ids.tally.select { |_, count| count > 1 }.keys
assert!(duplicates.empty?, "Duplicate requirement IDs: #{duplicates.join(", ")}.")

traceability = File.read(TRACEABILITY_PATH)
expected_digest = Digest::SHA256.hexdigest(requirement_lines.join("\n"))
digest_markers = traceability.scan(
  /<!-- p0-requirements-sha256: ([0-9a-f]{64}) -->/,
).flatten
assert!(digest_markers.length == 1, "Traceability must contain exactly one P0 requirements digest marker.")
assert!(
  digest_markers.first == expected_digest,
  "P0 requirements changed; review every mapping and set the digest to #{expected_digest}.",
)

rows = traceability.each_line.filter_map do |line|
  match = line.match(TRACEABILITY_ROW)
  next unless match

  {id: match[1], automated: match[2].strip, manual: match[3].strip}
end
traceability_ids = rows.map { |row| row.fetch(:id) }
traceability_duplicates = traceability_ids.tally.select { |_, count| count > 1 }.keys
assert!(
  traceability_duplicates.empty?,
  "Duplicate traceability IDs: #{traceability_duplicates.join(", ")}.",
)
assert!(
  traceability_ids == requirement_ids,
  "Traceability IDs or order differ. Expected #{requirement_ids.join(", ")}; got #{traceability_ids.join(", ")}.",
)

rows.each do |row|
  id = row.fetch(:id)
  evidence_cells = [row.fetch(:automated), row.fetch(:manual)]
  assert!(evidence_cells.any? { |cell| cell != "—" }, "#{id} has no automated or manual evidence.")

  evidence_cells.reject { |cell| cell == "—" }.each do |cell|
    links = cell.scan(/\[[^\]]+\]\(([^)]+)\)/).flatten
    assert!(!links.empty?, "#{id} evidence must use repository-local Markdown links.")
    links.each do |target|
      target = target.strip.delete_prefix("<").delete_suffix(">")
      assert!(
        !target.match?(%r{\A(?:[a-z]+:)?//}i) && !target.start_with?("/", "#"),
        "#{id} evidence must be repository-local: #{target}.",
      )
      relative_path = target.split("#", 2).first
      resolved_path = File.expand_path(relative_path, File.dirname(TRACEABILITY_PATH))
      assert!(File.exist?(resolved_path), "#{id} evidence target does not exist: #{target}.")
    end
  end
end

puts "Requirement traceability contracts passed for #{requirement_ids.length} P0 requirements."
