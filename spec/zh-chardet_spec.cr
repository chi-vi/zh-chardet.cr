require "spec"
require "../src/zh-chardet"

describe ZhChardet do
  # ... existing tests ...
  it "detects UTF-8" do
    ZhChardet.chardet("Hello World".to_slice).should eq("UTF-8")
    ZhChardet.chardet("你好".to_slice).should eq("UTF-8")
  end

  it "detects UTF-16 with BOM" do
    bytes = Bytes[0xFE, 0xFF, 0x00, 0x48]
    ZhChardet.chardet(bytes).should eq("UTF-16BE")
    bytes = Bytes[0xFF, 0xFE, 0x48, 0x00]
    ZhChardet.chardet(bytes).should eq("UTF-16LE")
  end

  # Test fixtures
  it "detects encodings from fixtures" do
    fixtures = {
      "big5.txt"    => "Big5",
      "euc-tw.txt"  => "EUC-TW",
      "gb18030.txt" => "GB18030",
      "utf-8.txt"   => "UTF-8",
    }

    fixtures.each do |filename, expected|
      path = File.join("spec/fixtures", filename)
      if File.exists?(path)
        content = File.read(path)
        # Assuming File.read returns UTF-8 string? No, it might try to decode.
        # We need raw bytes.
        # Using File.open logic to get bytes.
        bytes = File.open(path) { |f| b = Bytes.new(f.size); f.read_fully(b); b }

        detected = ZhChardet.chardet(bytes)
        # Note: GB18030 might be detected as GBK, but we standardize on return.
        # But if we return GB18030, fine.

        # GB18030 file might be valid GBK too.
        detected.should eq(expected), "Failed for #{filename}: Expected #{expected}, got #{detected}"
      else
        pending "Fixture #{filename} missing"
      end
    end
  end

  # Synthetic tests for missing fixtures
  it "detects ISO-2022-CN" do
    # ESC $ ) A
    bytes = Bytes[0x1B, 0x24, 0x29, 0x41, 0x21, 0x21] # "!!" in GB
    ZhChardet.chardet(bytes).should eq("ISO-2022-CN")
  end

  it "detects HZ-GB-2312" do
    # ~{ ... ~}
    bytes = Bytes[0x7E, 0x7B, 0x21, 0x21, 0x7E, 0x7D]
    ZhChardet.chardet(bytes).should eq("HZ-GB-2312")
  end
end
