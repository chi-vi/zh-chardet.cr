require "../src/zh-chardet"

puts ZhChardet.read_file("spec/fixtures/big5.txt")
puts ZhChardet.read_file("spec/fixtures/gb18030.txt")
puts ZhChardet.read_file("spec/fixtures/gb2312.txt")
puts ZhChardet.read_file("spec/fixtures/utf-8.txt")
puts ZhChardet.read_file("spec/fixtures/utf-8-2.txt")

# puts ZhChardet.read_file("spec/fixtures/utf-16be.txt")
# puts ZhChardet.read_file("spec/fixtures/utf-16le.txt")
