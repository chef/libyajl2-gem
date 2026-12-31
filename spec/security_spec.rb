require "spec_helper"

require "ffi"

module LibyajlSecurityFFI
  extend ::FFI::Library

  ffi_lib File.expand_path(File.join(Libyajl2.opt_path, ::FFI.map_library_name("yajl")))

  attach_function :yajl_alloc, %i{pointer pointer pointer}, :pointer
  attach_function :yajl_parse, %i{pointer pointer size_t}, :int
  attach_function :yajl_complete_parse, [:pointer], :int
  attach_function :yajl_free, [:pointer], :void
  attach_function :yajl_buf_alloc, [:pointer], :pointer
  attach_function :yajl_buf_append, %i{pointer pointer size_t}, :void

  # returns the strings yajl passes to its string callback
  def self.parse_strings(json)
    strings = []
    on_string = ::FFI::Function.new(:int, %i{pointer pointer size_t}) do |_ctx, ptr, len|
      strings << ptr.read_string(len).force_encoding("UTF-8")
      1
    end
    # yajl_callbacks is a struct of 11 function pointers, yajl_string is the 6th
    callbacks = ::FFI::MemoryPointer.new(:pointer, 11)
    callbacks.put_pointer(5 * ::FFI::Pointer.size, on_string)

    input = ::FFI::MemoryPointer.new(:char, json.bytesize)
    input.put_bytes(0, json)
    handle = yajl_alloc(callbacks, nil, nil)
    status = yajl_parse(handle, input, json.bytesize)
    status = yajl_complete_parse(handle) if status == 0
    raise "yajl_parse failed with status #{status}" unless status == 0

    strings
  ensure
    yajl_free(handle) if handle
  end
end

describe "CVE-2017-16516: decoding unpaired surrogates" do
  {
    "an escaped backslash" => ['"\ud800\\\\x"', "?\\x"],
    "an escaped backslash followed by u" => ['"\ud800\\\\u"', "?\\u"],
    "an escaped backslash at the end" => ['"\ud800\\\\"', "?\\"],
    "another escape" => ['"\ud800\n"', "?\n"],
    "a plain character" => ['"\ud800x"', "?x"],
    "a multibyte character" => ['"\ud800é"', "?é"],
    "nothing" => ['"\ud800"', "?"],
  }.each do |description, (json, expected)|
    it "keeps the rest of the string when followed by #{description}" do
      expect(LibyajlSecurityFFI.parse_strings(json)).to eq([expected])
    end
  end

  it "still decodes valid surrogate pairs" do
    expect(LibyajlSecurityFFI.parse_strings('"a\ud83d\ude00b"')).to eq(["a\u{1F600}b"])
  end
end

describe "CVE-2022-24795: buffer size overflow" do
  it "aborts instead of reallocating to a wrapped size" do
    skip "requires fork" unless Process.respond_to?(:fork)

    pid = fork do
      $stderr.reopen(File::NULL)
      memory = []
      malloc = ::FFI::Function.new(:pointer, %i{pointer size_t}) { |_ctx, size| (memory << ::FFI::MemoryPointer.new(size)).last }
      # only reached if the size check did not stop the append
      realloc = ::FFI::Function.new(:pointer, %i{pointer pointer size_t}) { |_ctx, _ptr, _size| exit!(3) }
      # yajl_alloc_funcs is a struct of malloc, realloc, free and ctx pointers
      funcs = ::FFI::MemoryPointer.new(:pointer, 4)
      funcs.put_array_of_pointer(0, [malloc, realloc])

      data = ::FFI::MemoryPointer.new(:char, 16)
      buf = LibyajlSecurityFFI.yajl_buf_alloc(funcs)
      LibyajlSecurityFFI.yajl_buf_append(buf, data, 16)
      LibyajlSecurityFFI.yajl_buf_append(buf, data, 2**(::FFI.type_size(:size_t) * 8 - 1))
      exit!(0)
    end
    _, status = Process.wait2(pid)

    expect(status.exitstatus).to be_nil
    expect(status.termsig).to eq(Signal.list["ABRT"])
  end
end
