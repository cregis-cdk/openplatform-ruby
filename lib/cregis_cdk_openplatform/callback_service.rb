# frozen_string_literal: true

require 'openssl'
require_relative 'json_serializer'
require_relative 'signature'

module CregisCdk
  module OpenPlatform
    # Signature verification for callback messages pushed by the Cregis
    # platform.
    #
    # Signature algorithm (HMAC-SHA256, hex):
    #   with event:    HMAC-SHA256(appSecret, appId + "." + event + "." + timestamp + "." + md5(sortedJSON(data)))
    #   without event: HMAC-SHA256(appSecret, appId + "." + timestamp + "." + md5(sortedJSON(data)))
    #
    # +timestamp+ is a Unix timestamp in milliseconds, passed as a string.
    #
    # Both methods accept keyword arguments or a single Hash:
    #
    #   service.verify_signature(app_secret: '...', app_id: '...', timestamp: '...', signature: '...')
    #   service.verify_signature({ app_secret: '...', app_id: '...', timestamp: '...', signature: '...' })
    class CallbackService
      # Verify a callback signature using HMAC-SHA256 (constant-time compare).
      def verify_signature(params = nil, **kwargs)
        options = merge_options(params, kwargs)
        signature = fetch_option(options, :signature)
        return false if signature.nil?

        expected = build_signature(
          app_secret: fetch_option(options, :app_secret, :appSecret),
          app_id: fetch_option(options, :app_id, :appId),
          timestamp: fetch_option(options, :timestamp),
          event: fetch_option(options, :event),
          data: fetch_option(options, :data)
        )
        secure_compare(expected, signature.to_s)
      end

      # Build a callback signature (useful for testing).
      def build_signature(params = nil, **kwargs)
        options = merge_options(params, kwargs)
        app_secret = fetch_option(options, :app_secret, :appSecret)
        app_id = fetch_option(options, :app_id, :appId)
        timestamp = fetch_option(options, :timestamp)
        event = fetch_option(options, :event)
        data = fetch_option(options, :data)

        sign_data = app_id.to_s.dup
        sign_data << ".#{event}" if event && !event.to_s.empty?
        sign_data << ".#{timestamp}"
        sign_data << ".#{build_data_digest(data)}" unless data.nil?

        OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new('SHA256'), app_secret.to_s, sign_data)
      end

      private

      def merge_options(params, kwargs)
        options = {}
        if params.is_a?(Hash)
          params.each { |key, value| options[key] = value }
        end
        kwargs.each { |key, value| options[key] = value }
        options
      end

      def fetch_option(options, *names)
        names.each do |name|
          return options[name] if options.key?(name)

          string_key = name.to_s
          return options[string_key] if options.key?(string_key)
        end
        nil
      end

      # Sorted-key JSON + MD5, matching the server-side implementation.
      def build_data_digest(data)
        Signature.md5(JsonSerializer.generate(sort_object_keys(data)))
      end

      # Recursively sort object keys, preserving nil values (JSON null).
      def sort_object_keys(obj)
        case obj
        when Hash
          entries = {}
          obj.each { |key, value| entries[key.to_s] = value }
          result = {}
          JsonSerializer.sort_strings(entries.keys).each do |key|
            result[key] = sort_object_keys(entries[key])
          end
          result
        when Array
          obj.map { |item| sort_object_keys(item) }
        else
          obj
        end
      end

      def secure_compare(expected, actual)
        return false unless expected.bytesize == actual.bytesize

        result = 0
        expected.bytes.zip(actual.bytes) { |x, y| result |= x ^ y }
        result.zero?
      end
    end
  end
end
