# frozen_string_literal: true

require 'json'
require 'timeout'
require_relative 'custody_errors'
require_relative 'sdk_error_code'

module CregisKit
  module OpenPlatform
    # Error raised for every SDK failure (configuration, transport, API and
    # custody business errors).
    class SDKError < StandardError
      RETRYABLE_CODES = [
        SDKErrorCode::HTTP_TIMEOUT,
        SDKErrorCode::HTTP_NETWORK_ERROR,
        SDKErrorCode::API_RATE_LIMITED,
        SDKErrorCode::API_SERVER_ERROR,
        429,
        500,
        502,
        503,
        504
      ].freeze

      # Symbolic error code: an SDKErrorCode::* constant or a numeric code.
      attr_reader :code
      alias error_code code

      # HTTP status of the failed response, when known.
      attr_reader :http_status

      # Extra context. For API errors this includes `'traceId'` and `'apiCode'`.
      attr_reader :details

      # Raw business code from the gateway/custody response (nil for transport errors).
      attr_reader :api_code

      # Symbolic custody constant (e.g. 'BOARD_NOT_EXIST'), or nil.
      attr_reader :api_constant
      alias constant api_constant

      # English meaning from the custody error registry, or nil.
      attr_reader :api_meaning

      # Custody error category: 'VALIDATION' | 'AUTH' | 'STATE' | 'CAPACITY' | 'INFRA', or nil.
      attr_reader :category

      # Gateway trace id, when present.
      attr_reader :trace_id

      # Whether the error is safe to retry (mirrors the Node SDK's isRetryable).
      attr_reader :is_retryable

      def initialize(code, message = nil, http_status = nil, details = nil)
        super(message.nil? ? code.to_s : message)
        @code = code
        @http_status = http_status
        @details = details

        api_code = extract_api_code(details)
        @api_code = api_code
        info = api_code.nil? ? nil : CUSTODY_ERROR_INFO[api_code]
        @api_constant = info ? info.constant : nil
        @api_meaning = info ? info.meaning : nil
        @category = info ? info.category : nil
        @trace_id = extract_trace_id(details)

        # Business errors are sticky unless the registry flags them as transient.
        @is_retryable = info ? info.retryable : determine_retryable
      end

      def name
        'SDKError'
      end

      def retryable?
        @is_retryable
      end
      alias is_retryable? retryable?

      def custody_error?
        !@api_code.nil? && !CUSTODY_ERROR_INFO[@api_code].nil?
      end
      alias is_custody_error? custody_error?

      def to_h
        {
          name: name,
          code: @code,
          message: message,
          http_status: @http_status,
          api_code: @api_code,
          api_constant: @api_constant,
          api_meaning: @api_meaning,
          category: @category,
          trace_id: @trace_id,
          details: @details,
          is_retryable: @is_retryable,
          backtrace: backtrace
        }
      end

      def to_json(*args)
        to_h.to_json(*args)
      end

      class << self
        # Build an SDKError from an API response (code, message, traceId).
        def from_api_response(code, message, http_status, trace_id = nil)
          mapped = map_api_error(code, message)
          new(
            mapped[:code],
            mapped[:message],
            http_status,
            { 'traceId' => trace_id, 'apiCode' => code }
          )
        end

        # Create a configuration error.
        def config_error(code, message)
          new(code, message)
        end

        # Wrap a transport-level exception.
        def network_error(error)
          msg = error.respond_to?(:message) ? error.message.to_s : error.to_s
          if timeout_error?(error, msg)
            new(SDKErrorCode::HTTP_TIMEOUT, 'Request timeout', 0)
          else
            new(SDKErrorCode::HTTP_NETWORK_ERROR, "Network error: #{msg}", 0)
          end
        end

        private

        def timeout_error?(error, message)
          error.is_a?(Timeout::Error) || message =~ /time\s*out|timed out/i ? true : false
        end

        # Map a gateway/custody business code to an SDK error code + message.
        def map_api_error(code, message)
          # ---- gateway codes (openplatform-api-service) ----
          case code
          when 40001
            return {
              code: SDKErrorCode::VALIDATION_MISSING_REQUIRED,
              message: "Missing required parameter: #{message}"
            }
          when 40002
            return {
              code: SDKErrorCode::VALIDATION_INVALID_FORMAT,
              message: "Invalid parameter format: #{message}"
            }
          when 40101, 40102, 40103, 40104, 40105, 40106, 40107
            return {
              code: SDKErrorCode::API_UNAUTHORIZED,
              message: "Authentication failed: #{message}"
            }
          when 40301
            return {
              code: SDKErrorCode::API_FORBIDDEN,
              message: "Access denied: #{message}"
            }
          when 40401
            return {
              code: SDKErrorCode::API_NOT_FOUND,
              message: "Resource not found: #{message}"
            }
          when 40901, 40902
            return {
              code: SDKErrorCode::API_CONFLICT,
              message: "Conflict: #{message}"
            }
          when 42901
            return {
              code: SDKErrorCode::API_RATE_LIMITED,
              message: "Rate limit exceeded: #{message}"
            }
          when 500
            return {
              code: SDKErrorCode::API_SERVER_ERROR,
              message: "Upstream failure (gateway dropped custody body): #{message}"
            }
          when 50001
            return {
              code: SDKErrorCode::API_SERVER_ERROR,
              message: "Server error: #{message}"
            }
          when 50301
            return {
              code: SDKErrorCode::API_SERVER_ERROR,
              message: "Service unavailable: #{message}"
            }
          end

          # ---- custody business codes ----
          info = code.is_a?(Numeric) ? CUSTODY_ERROR_INFO[code] : nil
          if info
            prefix = "Custody error [#{code}] #{info.constant}"
            has_message = !message.nil? && !message.to_s.empty? && message != info.constant
            text = has_message ? "#{prefix}: #{message}" : "#{prefix}: #{info.meaning}"

            case code
            when CustodyErrorCode::THIRD_PARTY_RESOURCE_KEY_NOT_EXISTS
              return { code: SDKErrorCode::CUSTODY_RESOURCE_NOT_EXISTS, message: text }
            when CustodyErrorCode::ACCOUNT_BALANCE_NOT_ENOUGH,
                 CustodyErrorCode::ADDRESS_BALANCE_NOT_ENOUGH
              return { code: SDKErrorCode::CUSTODY_INSUFFICIENT_FUNDS, message: text }
            end

            case info.category
            when 'VALIDATION'
              return { code: SDKErrorCode::CUSTODY_VALIDATION_ERROR, message: text }
            when 'STATE'
              return { code: SDKErrorCode::CUSTODY_STATE_ERROR, message: text }
            else
              return { code: SDKErrorCode::CUSTODY_BUSINESS_ERROR, message: text }
            end
          end

          if code.is_a?(Numeric) && code >= 40_000 && code < 50_000
            return {
              code: SDKErrorCode::API_ERROR,
              message: "API error [#{code}]: #{message}"
            }
          end

          { code: SDKErrorCode::API_ERROR, message: message }
        end
      end

      private

      def determine_retryable
        # Retry on network errors, timeouts, and 5xx server errors.
        if @http_status && @http_status != 0
          return @http_status >= 500 || @http_status == 0
        end

        RETRYABLE_CODES.include?(@code)
      end

      def extract_api_code(details)
        return nil unless details.is_a?(Hash)

        value =
          if details.key?('apiCode')
            details['apiCode']
          elsif details.key?(:apiCode)
            details[:apiCode]
          elsif details.key?(:api_code)
            details[:api_code]
          end
        value.is_a?(Numeric) ? value : nil
      end

      def extract_trace_id(details)
        return nil unless details.is_a?(Hash)

        return details['traceId'] if details.key?('traceId')
        return details[:traceId] if details.key?(:traceId)
        return details[:trace_id] if details.key?(:trace_id)

        nil
      end
    end

    # Human-readable message for each SDK error code.
    ERROR_CODE_MESSAGES = {
      SDKErrorCode::CONFIG_MISSING_BASE_URL => 'Configuration missing: baseUrl is required',
      SDKErrorCode::CONFIG_MISSING_APP_ID => 'Configuration missing: appId is required',
      SDKErrorCode::CONFIG_MISSING_APP_SECRET => 'Configuration missing: appSecret is required',
      SDKErrorCode::CONFIG_INVALID_APP_ID => 'Configuration invalid: appId must be a valid UUID',
      SDKErrorCode::TOKEN_NOT_FOUND => 'Token not found in response',
      SDKErrorCode::TOKEN_EXPIRED => 'Access token has expired',
      SDKErrorCode::TOKEN_REFRESH_FAILED => 'Failed to refresh access token',
      SDKErrorCode::SIGNATURE_INVALID => 'Invalid request signature',
      SDKErrorCode::SIGNATURE_TIMESTAMP_INVALID => 'Request timestamp is invalid or expired',
      SDKErrorCode::SIGNATURE_NONCE_MISSING => 'Request nonce is missing',
      SDKErrorCode::HTTP_REQUEST_FAILED => 'HTTP request failed',
      SDKErrorCode::HTTP_TIMEOUT => 'Request timed out',
      SDKErrorCode::HTTP_NETWORK_ERROR => 'Network connection error',
      SDKErrorCode::API_ERROR => 'API request failed',
      SDKErrorCode::API_UNAUTHORIZED => 'Authentication failed',
      SDKErrorCode::API_FORBIDDEN => 'Access forbidden',
      SDKErrorCode::API_NOT_FOUND => 'Resource not found',
      SDKErrorCode::API_CONFLICT => 'Resource conflict',
      SDKErrorCode::API_RATE_LIMITED => 'Rate limit exceeded',
      SDKErrorCode::API_SERVER_ERROR => 'Server error',
      SDKErrorCode::VALIDATION_ERROR => 'Validation error',
      SDKErrorCode::VALIDATION_MISSING_REQUIRED => 'Missing required field',
      SDKErrorCode::VALIDATION_INVALID_FORMAT => 'Invalid field format',
      SDKErrorCode::CUSTODY_VALIDATION_ERROR => 'Custody rejected the request (invalid parameters or business rule)',
      SDKErrorCode::CUSTODY_STATE_ERROR => 'Custody rejected the request because of the current state (missing/duplicate/pending)',
      SDKErrorCode::CUSTODY_RESOURCE_NOT_EXISTS => 'resourceKey does not exist or is not active in custody (400103)',
      SDKErrorCode::CUSTODY_INSUFFICIENT_FUNDS => 'Insufficient balance or poolable amount in custody',
      SDKErrorCode::CUSTODY_BUSINESS_ERROR => 'Other custody business error (see apiCode/apiConstant)'
    }.freeze

    # Node SDK compatible alias.
    ErrorCodeMessages = ERROR_CODE_MESSAGES
  end
end
