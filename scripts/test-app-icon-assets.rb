#!/usr/bin/env ruby

require "digest"
require "json"
require "zlib"

ROOT = File.expand_path("..", __dir__)
IOS_DIRECTORY = File.join(ROOT, "app", "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
IOS_LAUNCH_DIRECTORY = File.join(ROOT, "app", "ios", "Runner", "Assets.xcassets", "LaunchImage.imageset")
ANDROID_DIRECTORY = File.join(ROOT, "app", "android", "app", "src", "main", "res")
PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b

def fail!(message)
  warn(message)
  exit(1)
end

def png_info(path)
  data = File.binread(path, 33)
  fail!("App icon is not a valid PNG: #{path}") unless data.start_with?(PNG_SIGNATURE)
  fail!("App icon PNG is missing its IHDR chunk: #{path}") unless data.byteslice(12, 4) == "IHDR"
  {
    width: data.byteslice(16, 4).unpack1("N"),
    height: data.byteslice(20, 4).unpack1("N"),
    bit_depth: data.getbyte(24),
    color_type: data.getbyte(25)
  }
end

def png_chunk_types(path)
  png = File.binread(path)
  fail!("App icon is not a valid PNG: #{path}") unless png.start_with?(PNG_SIGNATURE)
  offset = PNG_SIGNATURE.bytesize
  chunks = []
  while offset < png.bytesize
    fail!("App icon PNG has a truncated chunk header: #{path}") if offset + 12 > png.bytesize
    length = png.byteslice(offset, 4).unpack1("N")
    type = png.byteslice(offset + 4, 4)
    fail!("App icon PNG has a truncated #{type} chunk: #{path}") if offset + length + 12 > png.bytesize
    chunks << type
    offset += length + 12
    break if type == "IEND"
  end
  chunks
end

def paeth(left, up, up_left)
  estimate = left + up - up_left
  distances = [(estimate - left).abs, (estimate - up).abs, (estimate - up_left).abs]
  [left, up, up_left][distances.each_index.min_by { |index| distances[index] }]
end

def rgba_rows(path, width:, height:)
  png = File.binread(path)
  compressed = +"".b
  offset = PNG_SIGNATURE.bytesize
  while offset < png.bytesize
    length = png.byteslice(offset, 4).unpack1("N")
    type = png.byteslice(offset + 4, 4)
    compressed << png.byteslice(offset + 8, length) if type == "IDAT"
    offset += length + 12
  end

  scanlines = Zlib.inflate(compressed)
  stride = width * 4
  previous = Array.new(stride, 0)
  position = 0
  Array.new(height) do
    filter = scanlines.getbyte(position)
    position += 1
    row = scanlines.byteslice(position, stride).bytes
    position += stride
    row.each_index do |index|
      left = index >= 4 ? row[index - 4] : 0
      up = previous[index]
      up_left = index >= 4 ? previous[index - 4] : 0
      predictor = case filter
                  when 0 then 0
                  when 1 then left
                  when 2 then up
                  when 3 then (left + up) / 2
                  when 4 then paeth(left, up, up_left)
                  else fail!("App icon PNG uses an unsupported row filter: #{path}")
                  end
      row[index] = (row[index] + predictor) & 0xFF
    end
    previous = row
  end
end

def validate_round_alpha!(path, size:)
  rows = rgba_rows(path, width: size, height: size)
  corner_alphas = [rows.first[3], rows.first[-1], rows.last[3], rows.last[-1]]
  fail!("Round Android icon corners must be transparent: #{path}") unless corner_alphas.all?(&:zero?)
  center_alpha = rows[size / 2][((size / 2) * 4) + 3]
  fail!("Round Android icon center must be opaque: #{path}") unless center_alpha == 0xFF
end

def validate_full_square_alpha!(path, size:)
  rows = rgba_rows(path, width: size, height: size)
  fail!("Google Play icon must keep every pixel opaque while retaining its alpha channel: #{path}") unless rows.all? do |row|
    row.each_slice(4).all? { |pixel| pixel[3] == 0xFF }
  end
  expected_corner = [0x40, 0x56, 0xA1, 0xFF]
  corners = [rows.first.first(4), rows.first.last(4), rows.last.first(4), rows.last.last(4)]
  fail!("Google Play icon must use the full square background without a pre-applied mask: #{path}") unless corners.all? { |pixel| pixel == expected_corner }
end

def validate_png!(path, size:, color_type:)
  fail!("App icon is missing: #{path}") unless File.file?(path) && File.size?(path)
  info = png_info(path)
  fail!("App icon has the wrong dimensions: #{path} is #{info[:width]}x#{info[:height]}") unless info[:width] == size && info[:height] == size
  fail!("App icon must use 8-bit color: #{path}") unless info[:bit_depth] == 8
  case color_type
  when :rgba
    fail!("RGBA app icon must use PNG color type 6: #{path}") unless info[:color_type] == 6
  when :rgb
    fail!("Opaque app icon must use RGB color without an alpha channel: #{path}") unless info[:color_type] == 2
  else
    fail!("Unknown app icon color contract: #{color_type}")
  end
end

ios_sizes = {
  "Icon-App-20x20@1x.png" => 20,
  "Icon-App-20x20@2x.png" => 40,
  "Icon-App-20x20@3x.png" => 60,
  "Icon-App-29x29@1x.png" => 29,
  "Icon-App-29x29@2x.png" => 58,
  "Icon-App-29x29@3x.png" => 87,
  "Icon-App-40x40@1x.png" => 40,
  "Icon-App-40x40@2x.png" => 80,
  "Icon-App-40x40@3x.png" => 120,
  "Icon-App-60x60@2x.png" => 120,
  "Icon-App-60x60@3x.png" => 180,
  "Icon-App-76x76@1x.png" => 76,
  "Icon-App-76x76@2x.png" => 152,
  "Icon-App-83.5x83.5@2x.png" => 167,
  "Icon-App-1024x1024@1x.png" => 1024
}

contents = JSON.parse(File.read(File.join(IOS_DIRECTORY, "Contents.json")))
catalog_filenames = contents.fetch("images").filter_map { |image| image["filename"] }.uniq.sort
fail!("iOS app icon catalog and generated file set differ.") unless catalog_filenames == ios_sizes.keys.sort
ios_sizes.each do |filename, size|
  validate_png!(File.join(IOS_DIRECTORY, filename), size: size, color_type: :rgb)
end

launch_sizes = {
  "LaunchImage.png" => 96,
  "LaunchImage@2x.png" => 192,
  "LaunchImage@3x.png" => 288
}
launch_contents = JSON.parse(File.read(File.join(IOS_LAUNCH_DIRECTORY, "Contents.json")))
launch_filenames = launch_contents.fetch("images").filter_map { |image| image["filename"] }.uniq.sort
fail!("iOS launch image catalog and generated file set differ.") unless launch_filenames == launch_sizes.keys.sort
launch_sizes.each do |filename, size|
  path = File.join(IOS_LAUNCH_DIRECTORY, filename)
  validate_png!(path, size: size, color_type: :rgba)
  rows = rgba_rows(path, width: size, height: size)
  corners = [rows.first[3], rows.first[-1], rows.last[3], rows.last[-1]]
  fail!("iOS launch image corners must be transparent: #{path}") unless corners.all?(&:zero?)
  center_alpha = rows[size / 2][((size / 2) * 4) + 3]
  fail!("iOS launch image center must be opaque: #{path}") unless center_alpha == 0xFF
end

launch_storyboard = File.read(File.join(ROOT, "app", "ios", "Runner", "Base.lproj", "LaunchScreen.storyboard"))
fail!("iOS launch storyboard must use the MarkSpeak launch image.") unless launch_storyboard.include?('image="LaunchImage"')
fail!("iOS launch storyboard must declare the 96-point launch image.") unless launch_storyboard.include?('<image name="LaunchImage" width="96" height="96"/>')

android_sizes = {
  "mdpi" => 48,
  "hdpi" => 72,
  "xhdpi" => 96,
  "xxhdpi" => 144,
  "xxxhdpi" => 192
}
android_sizes.each do |density, size|
  directory = File.join(ANDROID_DIRECTORY, "mipmap-#{density}")
  validate_png!(File.join(directory, "ic_launcher.png"), size: size, color_type: :rgb)
  round_icon = File.join(directory, "ic_launcher_round.png")
  validate_png!(round_icon, size: size, color_type: :rgba)
  validate_round_alpha!(round_icon, size: size)
end

store_master = File.join(ROOT, "store", "assets", "app-icon-1024.png")
ios_master = File.join(IOS_DIRECTORY, "Icon-App-1024x1024@1x.png")
validate_png!(store_master, size: 1024, color_type: :rgb)
fail!("Store and iOS app icon masters differ.") unless Digest::SHA256.file(store_master) == Digest::SHA256.file(ios_master)

google_play_icon = File.join(ROOT, "store", "assets", "google-play-icon-512.png")
validate_png!(google_play_icon, size: 512, color_type: :rgba)
fail!("Google Play icon exceeds the 1024KB upload limit.") if File.size(google_play_icon) > 1024 * 1024
fail!("Google Play icon must declare the sRGB color space.") unless png_chunk_types(google_play_icon).include?("sRGB")
validate_full_square_alpha!(google_play_icon, size: 512)

manifest = File.read(File.join(ROOT, "app", "android", "app", "src", "main", "AndroidManifest.xml"))
fail!("Android manifest must reference the adaptive launcher icon.") unless manifest.include?('android:icon="@mipmap/ic_launcher"')
fail!("Android manifest must reference the round launcher icon.") unless manifest.include?('android:roundIcon="@mipmap/ic_launcher_round"')

adaptive_icons = [
  File.join(ANDROID_DIRECTORY, "mipmap-anydpi-v26", "ic_launcher.xml"),
  File.join(ANDROID_DIRECTORY, "mipmap-anydpi-v26", "ic_launcher_round.xml"),
  File.join(ANDROID_DIRECTORY, "mipmap-anydpi-v33", "ic_launcher.xml"),
  File.join(ANDROID_DIRECTORY, "mipmap-anydpi-v33", "ic_launcher_round.xml")
]
adaptive_icons.each do |path|
  content = File.read(path)
  %w[ic_launcher_background ic_launcher_foreground].each do |resource|
    fail!("Android adaptive icon is missing #{resource}: #{path}") unless content.include?(resource)
  end
end

adaptive_icons.last(2).each do |path|
  fail!("Android 13 adaptive icon is missing its monochrome layer: #{path}") unless File.read(path).include?("ic_launcher_monochrome")
end

background = File.read(File.join(ANDROID_DIRECTORY, "values", "colors.xml"))
foreground = File.read(File.join(ANDROID_DIRECTORY, "drawable", "ic_launcher_foreground.xml"))
monochrome = File.read(File.join(ANDROID_DIRECTORY, "drawable", "ic_launcher_monochrome.xml"))
fail!("Android launcher background palette changed unexpectedly.") unless background.include?("#4056A1")
%w[#FCFCFF #26336E #FFC857].each do |color|
  fail!("Android launcher foreground is missing #{color}.") unless foreground.include?(color)
end
fail!("Android monochrome launcher layer must be an opaque white mask.") unless monochrome.include?("#FFFFFFFF")
%w[android:pivotX="54" android:pivotY="54" android:scaleX="0.78" android:scaleY="0.78"].each do |attribute|
  [foreground, monochrome].each do |resource|
    fail!("Android adaptive icon safe-zone transform changed unexpectedly: #{attribute}") unless resource.include?(attribute)
  end
end

puts "App icon asset contracts passed."
puts "Validated #{ios_sizes.length} iOS app icons, #{launch_sizes.length} iOS launch images, #{android_sizes.length * 2} Android raster, Google Play listing, and adaptive icon resources."
