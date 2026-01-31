module ZhChardet
  VERSION = "0.1.0"

  def self.chardet(input : Bytes) : String
    # 1. BOM Check
    if input.size >= 3 && input[0] == 0xEF && input[1] == 0xBB && input[2] == 0xBF
      return "UTF-8"
    elsif input.size >= 2 && input[0] == 0xFE && input[1] == 0xFF
      return "UTF-16BE"
    elsif input.size >= 2 && input[0] == 0xFF && input[1] == 0xFE
      return "UTF-16LE"
    end

    # 2. Slice for initial checking (max 1024 bytes)
    sample = input.size > 1024 ? input[0, 1024] : input

    # 3. Escape Sequence / Distinctive checks
    # ISO-2022-CN: ESC $ ) A, ESC $ ) G, ESC $ * H, ...
    if sample.size >= 4
      # Decode as UTF-8 (ASCII compatible), skipping invalid bytes to find escape sequences
      sample_str = String.new(sample, "UTF-8", invalid: :skip)
      if sample_str.includes?("\e$)A") || sample_str.includes?("\e$)G") ||
         sample_str.includes?("\e$*H") || sample_str.includes?("\e$+I")
        return "ISO-2022-CN"
      end
    end

    # HZ-GB-2312: ~{ ... ~}
    if sample.size >= 2
      sample_str = String.new(sample, "UTF-8", invalid: :skip)
      if sample_str.includes?("~{") && sample_str.includes?("~}")
        return "HZ-GB-2312"
      end
    end

    # 4. UTF-8 (Strict Priority)
    if valid_utf8?(sample)
      return "UTF-8"
    end

    # 5. Disambiguate GB18030 vs Big5 vs EUC-TW
    # EUC-TW uses SS2 (0x8E) + A1-BE + A1-FE + A1-FE.
    # While GB18030 is very broad, EUC-TW has specific structure.
    # We add EUC-TW to candidates. Scoring might not be enough because valid EUC-TW
    # might effectively be valid GB18030 or Big5 garbage.
    # However, EUC-TW usually produces valid Hanzi.

    candidates = ["GB18030", "Big5", "EUC-TW"]
    best_enc = "Unknown"
    best_score = -1

    candidates.each do |enc|
      valid, score = check_encoding_and_score(sample, enc)
      if valid
        if score > best_score
          best_enc = enc
          best_score = score
        end
      end
    end

    best_enc
  end

  def self.read_string(input : Bytes) : String
    encoding = chardet(input)
    if encoding == "Unknown"
      raise ArgumentError.new("Unknown encoding")
    end

    if encoding == "HZ-GB-2312"
      return decode_hz(input)
    end

    String.new(input, encoding)
  end

  private def self.decode_hz(bytes : Bytes) : String
    io = IO::Memory.new
    gb_mode = false
    i = 0
    while i < bytes.size
      b = bytes[i]
      if b == 0x7E # ~
        if i + 1 < bytes.size
          clicked = bytes[i + 1]
          if clicked == 0x7B # {
            gb_mode = true
            i += 2
          elsif clicked == 0x7D # }
            gb_mode = false
            i += 2
          elsif clicked == 0x7E # ~
            io.write_byte(0x7E)
            i += 2
          elsif clicked == 0x0A # \n
            # Line continuation, ignore
            i += 2
          else
            # Unknown escape, write ~
            io.write_byte(0x7E)
            i += 1
          end
        else
          io.write_byte(0x7E)
          i += 1
        end
      elsif gb_mode
        # In GB mode, 2 bytes form a char.
        # Check high bit is unset (HZ uses 7-bit).
        if (b & 0x80) == 0 && i + 1 < bytes.size
          b2 = bytes[i + 1]
          # Convert to GB2312/EUC-CN: set high bit
          gb_b1 = b | 0x80
          gb_b2 = b2 | 0x80
          # We can decode this pair using GB2312 or just write binary if we want later decode?
          # IO::Memory writes bytes. We construct a byte buffer of GBK then decode?
          # Or better: construct GBK byte stream then decode at end.
          io.write_byte(gb_b1)
          io.write_byte(gb_b2)
          i += 2
        else
          # Invalid for GB mode? Fallback to ASCII?
          io.write_byte(b)
          i += 1
        end
      else
        io.write_byte(b)
        i += 1
      end
    end

    # The buffer now contains EUC-CN (GBK) equivalent bytes
    String.new(io.to_slice, "GB18030", invalid: :skip)
  end

  def self.read_file(input : String | Path) : String
    File.open(input) do |f|
      sample = f.read_string({f.size, 1024}.min).to_slice
      f.rewind

      f.set_encoding(chardet(sample), invalid: :skip)
      f.gets_to_end
    end
  end

  private def self.valid_utf8?(bytes : Bytes) : Bool
    valid, _ = check_encoding_and_score(bytes, "UTF-8")
    valid
  end

  private def self.check_encoding_and_score(bytes : Bytes, encoding : String) : Tuple(Bool, Int32)
    str = nil

    # Try full slice first
    begin
      str = String.new(bytes, encoding)
    rescue
      # Try removing up to 3 trailing bytes to handle truncated characters from slicing
      (1..3).each do |i|
        break if bytes.size <= i
        begin
          str = String.new(bytes[0, bytes.size - i], encoding)
          break
        rescue
        end
      end
    end

    return {false, 0} if str.nil?

    # Score: Count Han characters
    score = str.scan(/\p{Han}/).size

    if encoding == "EUC-TW"
      # Boost score if valid SS2 sequences are found (definitive EUC-TW feature)
      ss2_count = 0
      i = 0
      while i < bytes.size - 3
        if bytes[i] == 0x8E &&
           bytes[i + 1] >= 0xA1 && bytes[i + 1] <= 0xB0 &&
           bytes[i + 2] >= 0xA1 && bytes[i + 2] <= 0xFE &&
           bytes[i + 3] >= 0xA1 && bytes[i + 3] <= 0xFE
          ss2_count += 1
          i += 4
        else
          i += 1
        end
      end
      # Significant boost per SS2 sequence
      score += ss2_count * 5
    end

    {true, score}
  end
end
