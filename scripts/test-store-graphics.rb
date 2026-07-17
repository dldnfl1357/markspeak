#!/usr/bin/env ruby

require "zlib"

ROOT = File.expand_path("..", __dir__)
FEATURE_GRAPHIC = File.join(
  ROOT,
  "store",
  "assets",
  "google-play-feature-graphic-1024x500.png"
)
PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b
EXPECTED_SIZE = [1024, 500].freeze
MAX_REPOSITORY_BYTES = 1024 * 1024
SAFE_BOUNDS = { min_x: 128, max_x: 896, min_y: 64, max_y: 436 }.freeze
MARK_COLORS = {
  page: [0xFC, 0xFC, 0xFF],
  text: [0x26, 0x33, 0x6E],
  accent: [0xFF, 0xC8, 0x57]
}.freeze
MINIMUM_COLOR_PIXELS = { page: 40_000, text: 4_000, accent: 9_000 }.freeze

def fail!(message)
  warn(message)
  exit(1)
end

def png_chunks(path)
  png = File.binread(path)
  fail!("Store graphic is not a valid PNG: #{path}") unless png.start_with?(PNG_SIGNATURE)
  offset = PNG_SIGNATURE.bytesize
  chunks = []
  while offset < png.bytesize
    fail!("Store graphic PNG has a truncated chunk header: #{path}") if offset + 12 > png.bytesize
    length = png.byteslice(offset, 4).unpack1("N")
    type = png.byteslice(offset + 4, 4)
    fail!("Store graphic PNG has a truncated #{type} chunk: #{path}") if offset + length + 12 > png.bytesize
    chunks << [type, png.byteslice(offset + 8, length)]
    offset += length + 12
    break if type == "IEND"
  end
  fail!("Store graphic PNG is missing IEND: #{path}") unless chunks.last&.first == "IEND"
  chunks
end

def paeth(left, up, up_left)
  estimate = left + up - up_left
  distances = [(estimate - left).abs, (estimate - up).abs, (estimate - up_left).abs]
  [left, up, up_left][distances.each_index.min_by { |index| distances[index] }]
end

def rgb_rows(chunks, width:, height:)
  compressed = chunks.filter_map { |type, data| data if type == "IDAT" }.join
  scanlines = Zlib.inflate(compressed)
  stride = width * 3
  expected_bytes = height * (stride + 1)
  fail!("Store graphic has an unexpected decompressed size.") unless scanlines.bytesize == expected_bytes

  previous = Array.new(stride, 0)
  position = 0
  Array.new(height) do
    filter = scanlines.getbyte(position)
    position += 1
    row = scanlines.byteslice(position, stride).bytes
    position += stride
    row.each_index do |index|
      left = index >= 3 ? row[index - 3] : 0
      up = previous[index]
      up_left = index >= 3 ? previous[index - 3] : 0
      predictor = case filter
                  when 0 then 0
                  when 1 then left
                  when 2 then up
                  when 3 then (left + up) / 2
                  when 4 then paeth(left, up, up_left)
                  else fail!("Store graphic PNG uses unsupported row filter #{filter}.")
                  end
      row[index] = (row[index] + predictor) & 0xFF
    end
    previous = row
  end
end

def validate_mark_safe_area!(rows)
  points = Hash.new { |hash, key| hash[key] = [] }
  rows.each_with_index do |row, y|
    row.each_slice(3).with_index do |pixel, x|
      MARK_COLORS.each do |name, color|
        points[name] << [x, y] if pixel == color
      end
    end
  end

  points.each do |name, matches|
    minimum = MINIMUM_COLOR_PIXELS.fetch(name)
    fail!("Store graphic is missing the expected #{name} artwork.") if matches.length < minimum
    xs = matches.map(&:first)
    ys = matches.map(&:last)
    inside = xs.min >= SAFE_BOUNDS[:min_x] && xs.max <= SAFE_BOUNDS[:max_x] &&
      ys.min >= SAFE_BOUNDS[:min_y] && ys.max <= SAFE_BOUNDS[:max_y]
    fail!("Store graphic #{name} artwork escaped the central safe area.") unless inside
  end
end

fail!("Google Play feature graphic is missing or empty.") unless File.file?(FEATURE_GRAPHIC) && File.size?(FEATURE_GRAPHIC)
fail!("Google Play feature graphic exceeds the repository asset budget.") if File.size(FEATURE_GRAPHIC) > MAX_REPOSITORY_BYTES

chunks = png_chunks(FEATURE_GRAPHIC)
ihdr = chunks.assoc("IHDR")&.last
fail!("Google Play feature graphic is missing IHDR.") unless ihdr&.bytesize == 13
width, height = ihdr.byteslice(0, 8).unpack("NN")
fail!("Google Play feature graphic must be #{EXPECTED_SIZE.join("x")}.") unless [width, height] == EXPECTED_SIZE
fail!("Google Play feature graphic must use 8-bit color.") unless ihdr.getbyte(8) == 8
fail!("Google Play feature graphic must be a 24-bit RGB PNG without alpha.") unless ihdr.getbyte(9) == 2
fail!("Google Play feature graphic must declare sRGB.") unless chunks.any? { |type, _| type == "sRGB" }

validate_mark_safe_area!(rgb_rows(chunks, width: width, height: height))

puts "Store graphic contract passed."
puts "Validated Google Play feature graphic: #{width}x#{height}, #{File.size(FEATURE_GRAPHIC)} bytes, opaque sRGB RGB."
