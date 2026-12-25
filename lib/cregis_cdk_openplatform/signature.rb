# frozen_string_literal: true

require 'digest/md5'
require 'securerandom'
require_relative 'json_serializer'

module CregisCdk
  module OpenPlatform
    # Message signing utilities.
    #
    # Basic signature:
    #   MD5(appSecret + appId + timestamp + nonce + MD5(sortedBusinessJSON))
    #
    # Resource signature:
    #   MD5(appSecret + appId + authorizationId + timestamp + nonce + MD5(sortedBusinessJSON))
    #
    # Signing methods accept keyword arguments or a single Hash (snake_case or
    # camelCase keys are both accepted):
    #
    #   Signature.calculate_basic_signature(
    #     app_id: '...', app_secret: '...', timestamp: 1_742_947_200,
    #     nonce: '...', business: { key: 'value' }
    #   )
    #   Signature.calculate_basic_signature(
    #     { 'appId' => '...', 'appSecret' => '...', 'timestamp' => 1_742_947_200,
    #       'nonce' => '...', 'business' => { key: 'value' } }
    #   )
    module Signature
      extend self

      NONCE_CHARACTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
      UUID_REGEX = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

      # MD5 hex digest of +data+.
      def md5(data)
        Digest::MD5.hexdigest(data.to_s)
      end

      # Generate a cryptographically secure alphanumeric nonce.
      def generate_nonce(length = 32)
        Array.new(length) do
          NONCE_CHARACTERS[SecureRandom.random_number(NONCE_CHARACTERS.length)]
        end.join
      end

      # Current Unix timestamp in seconds.
      def get_timestamp
        Time.now.to_i
      end

      # Validate UUID format (same pattern as the Node SDK).
      def valid_uuid?(value)
        UUID_REGEX.match?(value.to_s)
      end

      # Recursively sort hash keys the way the gateway does before verifying.
      #
      # * Object keys are sorted alphabetically.
      # * Object entries whose value is nil are dropped (mirrors the Node
      #   SDK dropping null/undefined values).
      # * Array elements keep their order; hashes inside arrays are sorted.
      # * nil inside an array becomes an empty object (mirrors Node's
      #   sortKeys(null) -> {}).
      def sort_keys(obj)
        case obj
        when nil
          {}
        when Array
          obj.map { |item| sort_keys(item) }
        when Hash
          entries = {}
          obj.each do |key, value|
            next if value.nil?

            entries[key.to_s] = value
          end
          result = {}
          JsonSerializer.sort_strings(entries.keys).each do |key|
            result[key] = sort_keys(entries[key])
          end
          result
        else
          obj
        end
      end

      # Serialize a business payload to JSON with sorted keys.
      def serialize_with_sorted_keys(obj)
        JsonSerializer.generate(sort_keys(obj || {}))
      end

      # Calculate the Basic signature for /oauth/* endpoints.
      def calculate_basic_signature(params = nil, **kwargs)
        options = normalize_options(params, kwargs)
        serialized_business = serialize_with_sorted_keys(options[:business])
        business_md5 = md5(serialized_business)
        sign_string = "#{options[:app_id]}#{options[:timestamp]}#{options[:nonce]}#{business_md5}"
        md5("#{options[:app_secret]}#{sign_string}")
      end

      # Calculate the Resource signature for /third-party/* endpoints.
      def calculate_resource_signature(params = nil, **kwargs)
        options = normalize_options(params, kwargs)
        serialized_business = serialize_with_sorted_keys(options[:business])
        business_md5 = md5(serialized_business)
        sign_string = "#{options[:app_id]}#{options[:authorization_id]}#{options[:timestamp]}#{options[:nonce]}#{business_md5}"
        md5("#{options[:app_secret]}#{sign_string}")
      end

      # Build the `basic` block for a Basic-signed request.
      def build_basic_info(params = nil, **kwargs)
        options = normalize_options(params, kwargs)
        app_id = options[:app_id]
        app_secret = options[:app_secret]
        timestamp = options[:timestamp]
        nonce = options[:nonce]
        business = options[:business]

        {
          'appId' => app_id,
          'timestamp' => timestamp,
          'nonce' => nonce,
          'signature' => calculate_basic_signature(
            app_id: app_id,
            app_secret: app_secret,
            timestamp: timestamp,
            nonce: nonce,
            business: business
          )
        }
      end

      # Build the `basic` block for a Resource-signed request.
      def build_basic_info_with_authorization(params = nil, **kwargs)
        options = normalize_options(params, kwargs)
        app_id = options[:app_id]
        app_secret = options[:app_secret]
        authorization_id = options[:authorization_id]
        timestamp = options[:timestamp]
        nonce = options[:nonce]
        business = options[:business]

        {
          'appId' => app_id,
          'timestamp' => timestamp,
          'nonce' => nonce,
          'signature' => calculate_resource_signature(
            app_id: app_id,
            app_secret: app_secret,
            authorization_id: authorization_id,
            timestamp: timestamp,
            nonce: nonce,
            business: business
          ),
          'authorizationId' => authorization_id
        }
      end

      # Verify a timestamp is within +tolerance_seconds+ of now.
      def timestamp_valid?(timestamp, tolerance_seconds = 300)
        return false if timestamp.nil?

        (get_timestamp - timestamp.to_f).abs <= tolerance_seconds
      end

      private

      def normalize_options(params, kwargs)
        options = {}
        if params.is_a?(Hash)
          params.each { |key, value| options[normalize_option_key(key)] = value }
        end
        kwargs.each { |key, value| options[normalize_option_key(key)] = value }
        options
      end

      def normalize_option_key(key)
        key.to_s.gsub(/([a-z\d])([A-Z])/) do
          "#{Regexp.last_match(1)}_#{Regexp.last_match(2).downcase}"
        end.downcase.to_sym
      end
    end
  end
end
