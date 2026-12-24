# frozen_string_literal: true

# Compact JSON generation that matches JavaScript's JSON.stringify output.
#
# The Cregis gateway re-serializes the `business` payload with JavaScript /
# Node semantics before verifying the signature, so Ruby's default
# JSON.generate (which formats whole floats as "100.0" and exponents as
# "1.0e+21") would produce different signatures for payloads containing
# floats. This module normalizes numbers the same way JavaScript does.
require 'json'

module CregisKit
  module OpenPlatform
    module JsonSerializer
      extend self

      # Largest integer that JavaScript represents exactly (2**53 - 1 + 1?):
      # values with an absolute value above 2**53 lose precision when parsed by
      # a JavaScript runtime, so they are formatted through Float instead.
      JS_MAX_SAFE_INTEGER = 9_007_199_254_740_992

      # Wraps a pre-formatted number so JSON.generate embeds it verbatim.
      class RawNumber
        def initialize(text)
          @text = text
        end

        def to_json(*_args)
          @text
        end
      end

      # Serialize +value+ to compact JSON, matching JSON.stringify semantics.
      def generate(value)
        JSON.generate(normalize(value))
      end

      # Sort hash keys the way JavaScript's Array.prototype.sort does: by
      # UTF-16 code units (Ruby's default sort compares UTF-8 bytes, which
      # orders astral characters differently).
      def sort_strings(strings)
        strings.sort_by { |string| utf16_bytes(string) }
      end

      # Recursively convert +value+ into objects JSON.generate understands,
      # replacing numbers with JS-compatible pre-formatted numbers.
      def normalize(value)
        case value
        when Hash
          result = {}
          value.each do |key, item|
            result[key.to_s] = normalize(item)
          end
          result
        when Array
          value.map { |item| normalize(item) }
        when Symbol
          value.to_s
        when Integer, Float
          RawNumber.new(js_number_to_s(value))
        when Numeric
          RawNumber.new(js_number_to_s(value.to_f))
        else
          value
        end
      end

      # Format a number exactly like JavaScript's Number#toString (which is
      # what JSON.stringify uses).
      def js_number_to_s(value)
        if value.is_a?(Integer)
          return value.to_s if value.abs <= JS_MAX_SAFE_INTEGER
          value = value.to_f
        end

        float = value.to_f
        return 'null' if float.nan? || float.infinite?
        return '0' if float == 0.0

        sign = float < 0 ? '-' : ''
        text = float.abs.to_s
        match = /\A(\d+)(?:\.(\d+))?(?:[eE]([+-]?\d+))?\z/.match(text)
        return "#{sign}#{text}" unless match

        int_part = match[1]
        frac_part = match[2] || ''
        exp = (match[3] || '0').to_i

        digits = (int_part + frac_part).sub(/\A0+/, '')
        exp10 = exp - frac_part.length
        stripped = digits.sub(/0+\z/, '')
        exp10 += digits.length - stripped.length
        digits = stripped

        k = digits.length
        n = exp10 + k

        result =
          if k <= n && n <= 21
            digits + ('0' * (n - k))
          elsif n > 0 && n <= 21
            "#{digits[0, n]}.#{digits[n..-1]}"
          elsif n > -6 && n <= 0
            "0.#{'0' * (-n)}#{digits}"
          else
            exponent = n - 1
            mantissa = k == 1 ? digits : "#{digits[0]}.#{digits[1..-1]}"
            exponent_sign = exponent >= 0 ? "+#{exponent}" : exponent.to_s
            "#{mantissa}e#{exponent_sign}"
          end

        sign + result
      end

      private

      def utf16_bytes(string)
        string.to_s.encode(Encoding::UTF_16BE).b
      rescue EncodingError
        string.to_s.b
      end
    end
  end
end
