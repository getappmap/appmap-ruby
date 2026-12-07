# frozen_string_literal: true

require_relative 'value_inspector'

module AppMap
  # Formatters that describe values of particular classes in recordings, in
  # place of their #to_s.
  #
  # Formatters are registered by class or module *name*, so registering one
  # doesn't load (or require) the library that defines the class. A formatter
  # also applies to subclasses and to classes that include the module; the
  # nearest ancestor with a formatter wins.
  module DisplayString
    MODULE_NAME = Module.instance_method(:name)
    private_constant :MODULE_NAME

    # Cached for classes without a formatter. WeakMap only takes nil as a
    # value from Ruby 2.7.
    NONE = Object.new.freeze
    private_constant :NONE

    @formatters = {}

    class << self
      # Registers a block which describes instances of the class or module
      # called class_name; it should return a String.
      def register(class_name, &formatter)
        @formatters[class_name] = formatter
        clear_cache
      end

      # @return [String, nil] the description of value, or nil if no formatter
      #   applies to it. If the formatter fails, the class name: a formatter is
      #   often there because #to_s isn't safe to record, so falling back to it
      #   would be wrong.
      def format(value)
        formatter = formatter_for(value.class)
        return unless formatter

        begin
          formatter.call(value)
        rescue StandardError
          ValueInspector.best_class_name(value)
        end
      end

      private

      def formatter_for(cls)
        if (cached = @cache[cls])
          return cached.equal?(NONE) ? nil : cached
        end

        formatter = nil
        cls.ancestors.each do |mod|
          formatter = @formatters[MODULE_NAME.bind(mod).call]
          break if formatter
        end
        @cache[cls] = formatter || NONE
        formatter
      end

      # Class => formatter, or NONE. Weakly keyed, so classes replaced by code
      # reloading, or created at runtime with Class.new, can still be garbage
      # collected; a class keeps its name after its constant is removed, so
      # caching only named classes in a Hash wouldn't be enough.
      def clear_cache
        @cache = ObjectSpace::WeakMap.new
      end
    end

    clear_cache
  end
end

require_relative 'display_string/file'
require_relative 'display_string/net_http'
require_relative 'display_string/digest'
require_relative 'display_string/openssl'
