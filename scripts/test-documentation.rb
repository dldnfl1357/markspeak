#!/usr/bin/env ruby

require "pathname"
require "open3"
require "uri"

ROOT = File.expand_path("..", __dir__)
# Parser fixtures intentionally contain unresolved images and malformed syntax.
MARKDOWN_FIXTURE_ROOT = "app/test/fixtures/"
ALLOWED_EXTERNAL_SCHEMES = %w[http https mailto].freeze

def fail!(message)
  warn(message)
  exit(1)
end

def assert!(condition, message)
  fail!(message) unless condition
end

markdown_output, git_status = Open3.capture2(
  "git",
  "-C",
  ROOT,
  "ls-files",
  "--cached",
  "--others",
  "--exclude-standard",
  "-z",
  "--",
  "*.md",
)
fail!("Unable to enumerate Markdown documentation.") unless git_status.success?
DOCUMENTATION_PATHS = markdown_output
  .split("\0")
  .reject(&:empty?)
  .reject { |path| path.start_with?(MARKDOWN_FIXTURE_ROOT) }
  .uniq
  .sort
  .freeze

def markdown_body(path)
  outside_lines = []
  open_fence = nil

  File.readlines(path, chomp: true).each_with_index do |line, index|
    if open_fence
      marker = open_fence.fetch(:marker)
      length = open_fence.fetch(:length)
      closing = /^ {0,3}#{Regexp.escape(marker)}{#{length},}[ \t]*$/
      open_fence = nil if line.match?(closing)
      next
    end

    opening = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/)
    if opening
      marker_run = opening[1]
      info = opening[2]
      if marker_run.start_with?("`") && info.include?("`")
        fail!("Backtick code-fence info contains a backtick: #{path}:#{index + 1}.")
      end
      open_fence = {
        marker: marker_run[0],
        length: marker_run.length,
        line: index + 1,
      }
      next
    end

    outside_lines << line
  end

  if open_fence
    fail!("Unclosed code fence: #{path}:#{open_fence.fetch(:line)}.")
  end
  outside_lines.join("\n")
end

def heading_anchors(path)
  counts = Hash.new(0)
  markdown_body(path).each_line.filter_map do |line|
    match = line.match(/^ {0,3}\#{1,6}\s+(.+?)\s*\#*\s*$/)
    next unless match

    slug = match[1]
      .gsub(/<[^>]*>/, "")
      .delete("`*_~")
      .downcase
      .gsub(/[^\p{L}\p{N}\p{M}\-_ ]/u, "")
      .strip
      .gsub(/\s+/, "-")
    next if slug.empty?

    occurrence = counts[slug]
    counts[slug] += 1
    occurrence.zero? ? slug : "#{slug}-#{occurrence}"
  end
end

def markdown_targets(markdown)
  inline = markdown.scan(/!?\[[^\]]*\]\(([^)]+)\)/).flatten
  references = markdown.scan(/^\s{0,3}\[[^\]]+\]:\s*(\S+)/).flatten
  (inline + references).map do |raw_target|
    target = raw_target.strip
    if target.start_with?("<")
      target[/\A<([^>]*)>/, 1].to_s
    else
      target.split(/\s+/, 2).first.to_s
    end
  end
end

def validate_target!(source_path, raw_target)
  fail!("Empty Markdown link target: #{source_path}.") if raw_target.empty?
  if (scheme = raw_target[/\A([a-z][a-z0-9+.-]*):/i, 1])
    unless ALLOWED_EXTERNAL_SCHEMES.include?(scheme.downcase)
      fail!("Unsupported Markdown link scheme: #{source_path} -> #{raw_target}.")
    end
    return
  end
  if raw_target.start_with?("//")
    fail!("Protocol-relative Markdown links are not allowed: #{source_path} -> #{raw_target}.")
  end

  path_part, fragment = raw_target.split("#", 2)
  decoded_path = URI::DEFAULT_PARSER.unescape(path_part)
  target_path = if decoded_path.empty?
    source_path
  else
    File.expand_path(decoded_path, File.dirname(source_path))
  end
  relative_target = Pathname.new(target_path).relative_path_from(Pathname.new(ROOT)).to_s
  if relative_target == ".." || relative_target.start_with?("../")
    fail!("Markdown link escapes the repository: #{source_path} -> #{raw_target}.")
  end
  fail!("Broken Markdown link: #{source_path} -> #{raw_target}.") unless File.exist?(target_path)

  return if fragment.nil? || fragment.empty? || File.extname(target_path).downcase != ".md"

  expected_anchor = URI::DEFAULT_PARSER.unescape(fragment).downcase
  anchors = heading_anchors(target_path)
  fail!("Broken Markdown heading anchor: #{source_path} -> #{raw_target}.") unless anchors.include?(expected_anchor)
end

assert!(DOCUMENTATION_PATHS.length >= 15, "Documentation corpus is unexpectedly small.")
DOCUMENTATION_PATHS.each do |relative_path|
  path = File.join(ROOT, relative_path)
  assert!(File.file?(path), "Documentation file is missing: #{relative_path}.")
  markdown = markdown_body(path)
  markdown_targets(markdown).each { |target| validate_target!(path, target) }
end

puts "Documentation contracts passed for #{DOCUMENTATION_PATHS.length} Markdown files."
