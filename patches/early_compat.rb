# Early Ruby 1.8 + capture native mkxp Input before Essentials overwrites it
# Prefer deployed Kawariki copy, fall back to this repo's patches/ruby18.rb
_ruby18_support = ENV["TGOM_RUNTIME"] || ENV["TGOM_SUPPORT"]
_ruby18_support = File.expand_path("~/Library/Application Support/TGOM/4.2.3") if _ruby18_support.nil? || _ruby18_support.empty?
_ruby18_candidates = [
  File.expand_path("kawariki/libs/ruby18.rb", _ruby18_support),
  File.expand_path("ruby18.rb", __dir__)
]
_ruby18_candidates.each do |path|
  if File.exist?(path)
    require path
    break
  end
end

unless Thread.respond_to?(:critical)
  class Thread
    @critical = false
    class << self
      attr_accessor :critical
    end
  end
end
Thread.critical = false if Thread.respond_to?(:critical=)

# PE's "Ruby Utilities" later clobbers MRI String#bytesize / capitalize and
# Array#first/last. Snapshot now (preload, before Scripts.rxdata) so the
# on_boot overlay can put working methods back.
module TGMriCompat
  module_function

  def snapshot!
    @snap = {}
    @snap[:string_bytesize]     = String.instance_method(:bytesize)
    @snap[:string_capitalize]   = String.instance_method(:capitalize)
    @snap[:string_capitalize_b] = String.instance_method(:capitalize!)
    @snap[:array_first]         = Array.instance_method(:first)
    @snap[:array_last]          = Array.instance_method(:last)
    @snap
  rescue StandardError
    @snap ||= {}
  end

  def snap
    @snap || snapshot!
  end

  # Reinstall after PE scripts load. capitalize stays "first char only"
  # (PE style) but must not raise on "".
  def restore!
    s = snap
    String.send(:define_method, :bytesize, s[:string_bytesize]) if s[:string_bytesize]
    Array.send(:define_method, :first, s[:array_first]) if s[:array_first]
    Array.send(:define_method, :last, s[:array_last]) if s[:array_last]
    String.class_eval do
      def capitalize
        return dup if empty?
        out = dup
        ch = out[0]
        out[0] = ch.upcase if ch
        out
      end

      def capitalize!
        return self if empty?
        ch = self[0]
        self[0] = ch.upcase if ch
        self
      end
    end
    true
  end

  def ensure_temp!
    candidates = [ENV["TEMP"], ENV["TMP"], ENV["TMPDIR"], "/tmp"].compact
    candidates.each do |c|
      begin
        dir = c.to_s
        Dir.mkdir(dir) unless File.directory?(dir)
        next unless File.directory?(dir)
        dir = File.realpath(dir)
        ENV["TEMP"] = dir
        ENV["TMP"] = dir
        return dir
      rescue StandardError
      end
    end
    ENV["TEMP"] = "/tmp"
    ENV["TMP"] = "/tmp"
    "/tmp"
  end

  # PE uses this as "can I File.open this path". Directories must not count
  # (macOS File.open(dir) raises EISDIR; RGSS often returned a dummy).
  def install_safe_exists!
    # Essentials defines top-level methods on Object, ahead of Kernel in lookup.
    Object.send(:define_method, :safeExists?) do |f|
      return false if f.nil? || f == ""
      path = f.to_s
      begin
        return false if File.directory?(path)
        File.exist?(path)
      rescue Errno::ENOENT, Errno::EINVAL, Errno::EACCES, Errno::EISDIR, ArgumentError
        false
      end
    end
    Object.send(:private, :safeExists?)
  end
end

TGMriCompat.snapshot!
TGMriCompat.ensure_temp!
TGMriCompat.install_safe_exists!
# ---------------------------------------------------------------------------
# sprintf / format / String#% — Ruby 1.8 → 3 compatibility
#
# Classic PE/RGSS bugs under modern Ruby (mkxp-z):
#   sprintf("%02x", s[0])  # Ruby 1.8: s[0] was Fixnum byte; now String → ArgumentError
#   sprintf("%d", nil)     # TypeError
#   "%%%02x" % char        # same via String#%
#
# Strategy: try native sprintf first; on Integer conversion errors, coerce args
# (single-byte String → ord, digit String → to_i, nil → 0) and retry once.
# Successful paths (%s, normal numbers) are unchanged.
# ---------------------------------------------------------------------------
module TGSprintfCompat
  module_function

  # Let Ruby choose the conversion for each directive. Replacing *every*
  # string with its first byte also changed labels in formats like "%s x%d".
  RetryArg = Struct.new(:value) do
    def to_s
      value.to_s
    end

    def inspect
      value.inspect
    end

    def to_int
      return 0 if value.nil?
      Integer(value.to_s)
    rescue ArgumentError
      raise unless value.is_a?(String)
      return value.to_i if value.match?(/\A[+-]?\d+(?:\.\d+)?\z/)
      value.getbyte(0) || 0
    end

    def to_f
      value.nil? ? 0.0 : Float(value.to_s)
    end
  end

  def coerce_args(args)
    args.map do |arg|
      if arg.nil? || arg.is_a?(String) || arg.is_a?(Symbol)
        RetryArg.new(arg)
      else
        arg
      end
    end
  end

  def sprintf_retry(orig_method, fmt, args)
    coerced = coerce_args(args)
    orig_method.call(fmt, *coerced)
  end
end

module Kernel
  alias_method :__tg_sprintf_orig, :sprintf unless method_defined?(:__tg_sprintf_orig)
  alias_method :__tg_format_orig, :format unless method_defined?(:__tg_format_orig)

  def sprintf(fmt, *args)
    __tg_sprintf_orig(fmt, *args)
  rescue ArgumentError, TypeError => e
    msg = e.message.to_s
    unless msg =~ /Integer|nil into Integer|invalid value for Integer|can't convert/i
      raise
    end
    TGSprintfCompat.sprintf_retry(method(:__tg_sprintf_orig), fmt, args)
  end
  module_function :sprintf

  def format(fmt, *args)
    __tg_format_orig(fmt, *args)
  rescue ArgumentError, TypeError => e
    msg = e.message.to_s
    unless msg =~ /Integer|nil into Integer|invalid value for Integer|can't convert/i
      raise
    end
    TGSprintfCompat.sprintf_retry(method(:__tg_format_orig), fmt, args)
  end
  module_function :format
end

class String
  alias_method :__tg_percent_orig, :% unless method_defined?(:__tg_percent_orig)

  def %(arg)
    __tg_percent_orig(arg)
  rescue ArgumentError, TypeError => e
    msg = e.message.to_s
    unless msg =~ /Integer|nil into Integer|invalid value for Integer|can't convert/i
      raise
    end
    args = arg.is_a?(Array) ? arg : [arg]
    coerced = TGSprintfCompat.coerce_args(args)
    __tg_percent_orig(arg.is_a?(Array) ? coerced : coerced[0])
  end

  # Ruby 1.8: str[i] was a Fixnum byte; Integer comparisons like
  #   filestring[0]==0x47   (GIF magic)
  #   file[file.length-1]!=0x2F  (trailing slash)
  #   line[0]==0xEF && line[1]==0xBB && line[2]==0xBF  (UTF-8 BOM)
  # In Ruby 1.9+ str[i] is a String, so == Integer is always false.
  # When the left side is a single-byte string, compare as byte.
  alias_method :__tg_str_eq, :== unless method_defined?(:__tg_str_eq)
  def ==(other)
    if other.is_a?(Integer) && bytesize == 1
      return getbyte(0) == other
    end
    __tg_str_eq(other)
  end

  # Windows PE often does ENV["TEMP"]+"\\file.ext". On Unix TEMP is "/tmp"
  # and that yields "/tmp\\file" (wrong). Treat unix_base + "\\..." as File.join.
  alias_method :__tg_str_plus, :+ unless method_defined?(:__tg_str_plus)
  def +(other)
    if other.is_a?(String) && other.start_with?("\\") && include?("/") && !include?("\\")
      rest = other.tr("\\", "/")
      rest = rest.sub(%r{\A/+}, "")
      return File.join(self, rest)
    end
    __tg_str_plus(other)
  end
end

STDERR.puts "[tg-early] sprintf/format/String#% + byte== + TEMP + MRI snapshot shims installed"
STDERR.flush
# Snapshot mkxp's built-in Input methods (Essentials replaces these with Win32API)
if defined?(Input)
  $TG_NATIVE_INPUT = {}
  %i[press? trigger? repeat? dir4 dir8].each do |m|
    if Input.respond_to?(m)
      $TG_NATIVE_INPUT[m] = Input.method(m)
    end
  end
  # Also keep raw key access if present
  if Input.respond_to?(:raw_key_states)
    $TG_NATIVE_INPUT[:raw_key_states] = Input.method(:raw_key_states)
  elsif defined?(System) && System.respond_to?(:raw_key_states)
    $TG_NATIVE_INPUT[:raw_key_states] = System.method(:raw_key_states)
  end
  STDERR.puts "[tg-early] saved native Input methods: #{$TG_NATIVE_INPUT.keys.inspect}"
  STDERR.flush
end
